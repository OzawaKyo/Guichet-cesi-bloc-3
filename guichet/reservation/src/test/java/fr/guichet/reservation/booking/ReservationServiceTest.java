package fr.guichet.reservation.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.ArgumentCaptor;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;

import fr.guichet.reservation.catalogue.CatalogueClient;
import fr.guichet.reservation.catalogue.CatalogueEvent;
import fr.guichet.reservation.common.BookingConflictException;
import fr.guichet.reservation.common.NotFoundException;
import fr.guichet.reservation.events.ReservationEvent;
import fr.guichet.reservation.inventory.EventInventory;
import fr.guichet.reservation.inventory.EventInventoryRepository;

@ExtendWith(MockitoExtension.class)
class ReservationServiceTest {

    private static final LocalDateTime NOW = LocalDateTime.of(2027, 1, 1, 12, 0);

    @Mock
    private ReservationRepository reservations;
    @Mock
    private EventInventoryRepository inventories;
    @Mock
    private CatalogueClient catalogue;
    @Mock
    private ReferenceGenerator references;
    @Mock
    private ApplicationEventPublisher events;

    private ReservationService service;

    @BeforeEach
    void setUp() {
        Clock clock = Clock.fixed(NOW.toInstant(ZoneOffset.UTC), ZoneId.of("UTC"));
        service = new ReservationService(reservations, inventories, catalogue, references, events, clock,
                Duration.ofMinutes(30));
    }

    private static CatalogueEvent event(LocalDateTime startsAt) {
        return new CatalogueEvent(7L, "Nova Echo", startsAt, new BigDecimal("39.50"),
                new CatalogueEvent.Venue("Zénith Paris", "Paris", 100));
    }

    private static ReservationRequest request(int quantity) {
        return new ReservationRequest(7L, " Alice Martin ", "Alice@Example.com", quantity);
    }

    @Test
    void bookReservesSeatsAndComputesTotal() {
        EventInventory inventory = new EventInventory(7L, 100);
        when(catalogue.findEvent(7L)).thenReturn(Optional.of(event(NOW.plusDays(10))));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));
        when(references.next()).thenReturn("G-ABCDEFGH");
        when(reservations.save(any())).thenAnswer(inv -> inv.getArgument(0));

        ReservationDto dto = service.book(request(3));

        assertThat(dto.reference()).isEqualTo("G-ABCDEFGH");
        assertThat(dto.totalPrice()).isEqualByComparingTo("118.50");
        assertThat(dto.customerName()).isEqualTo("Alice Martin");
        assertThat(dto.customerEmail()).isEqualTo("alice@example.com");
        assertThat(dto.status()).isEqualTo(ReservationStatus.PENDING_PAYMENT);
        assertThat(dto.paymentDeadline()).isEqualTo(NOW.plusMinutes(30));
        assertThat(inventory.remaining()).isEqualTo(97);
        verify(inventories).createIfAbsent(7L, 100);
        ReservationEvent published = published();
        assertThat(published.type()).isEqualTo(ReservationEvent.CREATED);
        assertThat(published.totalAmount()).isEqualByComparingTo("118.50");
        assertThat(published.paymentDeadline()).isEqualTo(NOW.plusMinutes(30));
        assertThat(published.customerName()).isEqualTo("Alice Martin");
        assertThat(published.eventStartsAt()).isEqualTo(NOW.plusDays(10));
        assertThat(published.venueName()).isEqualTo("Zénith Paris");
        assertThat(published.venueCity()).isEqualTo("Paris");
    }

    @Test
    void freeBookingIsConfirmedImmediately() {
        EventInventory inventory = new EventInventory(7L, 100);
        when(catalogue.findEvent(7L)).thenReturn(Optional.of(new CatalogueEvent(7L, "Expo libre", NOW.plusDays(3),
                BigDecimal.ZERO, new CatalogueEvent.Venue("Musée", "Lyon", 100))));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));
        when(references.next()).thenReturn("G-FREE0001");
        when(reservations.save(any())).thenAnswer(inv -> inv.getArgument(0));

        ReservationDto dto = service.book(request(2));

        assertThat(dto.status()).isEqualTo(ReservationStatus.CONFIRMED);
        ReservationEvent published = published();
        assertThat(published.type()).isEqualTo(ReservationEvent.CONFIRMED);
        assertThat(published.paymentDeadline()).isNull();
    }

    @Test
    void bookRefusesWhenNotEnoughSeats() {
        EventInventory inventory = new EventInventory(7L, 100);
        inventory.reserve(98);
        when(catalogue.findEvent(7L)).thenReturn(Optional.of(event(NOW.plusDays(10))));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));

        assertThatThrownBy(() -> service.book(request(3)))
                .isInstanceOf(BookingConflictException.class)
                .hasMessageContaining("2 place(s)")
                .extracting(ex -> ((BookingConflictException) ex).getRemaining()).isEqualTo(2);
        verify(reservations, never()).save(any());
    }

    @Test
    void bookRefusesPastEvent() {
        when(catalogue.findEvent(7L)).thenReturn(Optional.of(event(NOW.minusDays(1))));

        assertThatThrownBy(() -> service.book(request(1)))
                .isInstanceOf(BookingConflictException.class)
                .hasMessageContaining("passé");
    }

    @Test
    void bookRefusesUnknownEvent() {
        when(catalogue.findEvent(7L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.book(request(1))).isInstanceOf(NotFoundException.class);
    }

    private ReservationEvent published() {
        ArgumentCaptor<Object> captor = ArgumentCaptor.forClass(Object.class);
        verify(events).publishEvent(captor.capture());
        return (ReservationEvent) captor.getValue();
    }

    private static Reservation pendingReservation() {
        return new Reservation("G-ABCDEFGH", 7L, "Nova Echo", NOW.plusDays(10), "Zénith Paris", "Paris", "Alice",
                "alice@example.com", 2, new BigDecimal("39.50"), NOW.minusMinutes(5), NOW.plusMinutes(25));
    }

    @Test
    void paymentSucceededConfirmsReservation() {
        Reservation reservation = pendingReservation();
        when(reservations.lockByReference("G-ABCDEFGH")).thenReturn(Optional.of(reservation));

        service.onPaymentSucceeded("G-ABCDEFGH");

        assertThat(reservation.getStatus()).isEqualTo(ReservationStatus.CONFIRMED);
        assertThat(reservation.getPaymentDeadline()).isNull();
        ReservationEvent published = published();
        assertThat(published.type()).isEqualTo(ReservationEvent.CONFIRMED);
        assertThat(published.customerEmail()).isEqualTo("alice@example.com");
    }

    @Test
    void paymentFailedExpiresReservationAndNotifies() {
        Reservation reservation = pendingReservation();
        EventInventory inventory = new EventInventory(7L, 100);
        inventory.reserve(2);
        when(reservations.lockByReference("G-ABCDEFGH")).thenReturn(Optional.of(reservation));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));

        service.onPaymentFailed("G-ABCDEFGH");

        assertThat(reservation.getStatus()).isEqualTo(ReservationStatus.EXPIRED);
        assertThat(inventory.remaining()).isEqualTo(100);
        ReservationEvent published = published();
        assertThat(published.type()).isEqualTo(ReservationEvent.CANCELLED);
        assertThat(published.reason()).isEqualTo("Paiement non abouti");
    }

    @Test
    void freeReservationCancellationIsPublished() {
        Reservation reservation = new Reservation("G-FREE0001", 7L, "Expo libre", NOW.plusDays(3), "Musée", "Lyon",
                "Alice", "alice@example.com", 1, BigDecimal.ZERO, NOW.minusMinutes(5), NOW.plusMinutes(25));
        when(reservations.lockByReference("G-FREE0001")).thenReturn(Optional.of(reservation));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(new EventInventory(7L, 100)));

        service.cancel("G-FREE0001");

        ReservationEvent published = published();
        assertThat(published.type()).isEqualTo(ReservationEvent.CANCELLED);
        assertThat(published.reason()).isEqualTo("Annulée par le client");
    }

    @Test
    void overduePaymentsExpireAndReleaseSeats() {
        Reservation reservation = pendingReservation();
        EventInventory inventory = new EventInventory(7L, 100);
        inventory.reserve(2);
        when(reservations.lockOverdue(any(), any())).thenReturn(java.util.List.of(reservation));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));

        assertThat(service.expireOverduePayments()).isEqualTo(1);

        assertThat(reservation.getStatus()).isEqualTo(ReservationStatus.EXPIRED);
        assertThat(inventory.remaining()).isEqualTo(100);
        assertThat(published().type()).isEqualTo(ReservationEvent.CANCELLED);
    }

    @Test
    void cancelReleasesSeats() {
        Reservation reservation = pendingReservation();
        reservation.confirm();
        EventInventory inventory = new EventInventory(7L, 100);
        inventory.reserve(2);
        when(reservations.lockByReference("G-ABCDEFGH")).thenReturn(Optional.of(reservation));
        when(inventories.findForUpdate(7L)).thenReturn(Optional.of(inventory));

        ReservationDto dto = service.cancel("g-abcdefgh");

        assertThat(dto.status()).isEqualTo(ReservationStatus.CANCELLED);
        assertThat(dto.cancelledAt()).isEqualTo(NOW);
        assertThat(inventory.remaining()).isEqualTo(100);
        assertThat(published().type()).isEqualTo(ReservationEvent.CANCELLED);
        assertThatThrownBy(() -> service.cancel("G-ABCDEFGH"))
                .isInstanceOf(BookingConflictException.class)
                .hasMessageContaining("déjà annulée");
    }
}
