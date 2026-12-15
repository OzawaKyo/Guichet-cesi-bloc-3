package fr.guichet.reservation.booking;

import java.time.Clock;
import java.time.LocalDateTime;
import java.util.List;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import fr.guichet.reservation.catalogue.CatalogueClient;
import fr.guichet.reservation.catalogue.CatalogueEvent;
import fr.guichet.reservation.common.BookingConflictException;
import fr.guichet.reservation.common.NotFoundException;
import fr.guichet.reservation.inventory.AvailabilityDto;
import fr.guichet.reservation.inventory.EventInventory;
import fr.guichet.reservation.inventory.EventInventoryRepository;

@Service
public class ReservationService {

    private final ReservationRepository reservations;
    private final EventInventoryRepository inventories;
    private final CatalogueClient catalogue;
    private final ReferenceGenerator references;
    private final Clock clock;

    public ReservationService(ReservationRepository reservations, EventInventoryRepository inventories,
            CatalogueClient catalogue, ReferenceGenerator references, Clock clock) {
        this.reservations = reservations;
        this.inventories = inventories;
        this.catalogue = catalogue;
        this.references = references;
        this.clock = clock;
    }

    @Transactional
    public ReservationDto book(ReservationRequest request) {
        CatalogueEvent event = upcomingEvent(request.eventId());
        EventInventory inventory = lockInventory(event);

        int quantity = request.quantity();
        if (inventory.remaining() < quantity) {
            String message = inventory.remaining() == 0
                    ? "Cet événement est complet."
                    : "Il ne reste que " + inventory.remaining() + " place(s) pour cet événement.";
            throw new BookingConflictException(message, inventory.remaining());
        }
        inventory.reserve(quantity);

        Reservation reservation = new Reservation(references.next(), event.id(), event.title(), event.startsAt(),
                event.venue().name(), event.venue().city(), request.customerName().trim(),
                request.customerEmail().trim().toLowerCase(), quantity, event.priceFrom(), LocalDateTime.now(clock));
        return ReservationDto.from(reservations.save(reservation));
    }

    @Transactional
    public ReservationDto cancel(String reference) {
        Reservation reservation = find(reference);
        if (reservation.getStatus() == ReservationStatus.CANCELLED) {
            throw new BookingConflictException("Cette réservation est déjà annulée.");
        }
        if (!reservation.getEventStartsAt().isAfter(LocalDateTime.now(clock))) {
            throw new BookingConflictException("L'événement a déjà eu lieu : la réservation ne peut plus être annulée.");
        }
        inventories.findForUpdate(reservation.getEventId())
                .ifPresent(inventory -> inventory.release(reservation.getQuantity()));
        reservation.cancel(LocalDateTime.now(clock));
        return ReservationDto.from(reservation);
    }

    @Transactional(readOnly = true)
    public ReservationDto byReference(String reference) {
        return ReservationDto.from(find(reference));
    }

    @Transactional(readOnly = true)
    public List<ReservationDto> byEmail(String email) {
        return reservations.findByCustomerEmailIgnoreCaseOrderByCreatedAtDesc(email.trim()).stream()
                .map(ReservationDto::from)
                .toList();
    }

    /** Places restantes ; sans réservation encore, c'est la capacité de la salle. */
    @Transactional(readOnly = true)
    public AvailabilityDto availability(long eventId) {
        return inventories.findById(eventId)
                .map(AvailabilityDto::from)
                .orElseGet(() -> {
                    CatalogueEvent event = catalogue.findEvent(eventId)
                            .orElseThrow(() -> new NotFoundException("Événement introuvable : " + eventId));
                    int capacity = event.venue().capacity();
                    return new AvailabilityDto(eventId, capacity, 0, capacity);
                });
    }

    private CatalogueEvent upcomingEvent(long eventId) {
        CatalogueEvent event = catalogue.findEvent(eventId)
                .orElseThrow(() -> new NotFoundException("Événement introuvable : " + eventId));
        if (!event.startsAt().isAfter(LocalDateTime.now(clock))) {
            throw new BookingConflictException("Cet événement est déjà passé.");
        }
        return event;
    }

    private EventInventory lockInventory(CatalogueEvent event) {
        inventories.createIfAbsent(event.id(), event.venue().capacity());
        return inventories.findForUpdate(event.id())
                .orElseThrow(() -> new IllegalStateException("Stock introuvable pour l'événement " + event.id()));
    }

    private Reservation find(String reference) {
        return reservations.findByReference(reference.trim().toUpperCase())
                .orElseThrow(() -> new NotFoundException("Réservation introuvable : " + reference));
    }
}
