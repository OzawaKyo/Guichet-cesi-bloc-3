package fr.guichet.reservation.booking;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.List;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import fr.guichet.reservation.catalogue.CatalogueClient;
import fr.guichet.reservation.catalogue.CatalogueEvent;
import fr.guichet.reservation.common.BookingConflictException;
import fr.guichet.reservation.common.NotFoundException;
import fr.guichet.reservation.events.ReservationEvent;
import fr.guichet.reservation.inventory.AvailabilityDto;
import fr.guichet.reservation.inventory.EventInventory;
import fr.guichet.reservation.inventory.EventInventoryRepository;

@Service
public class ReservationService {

    private static final Logger log = LoggerFactory.getLogger(ReservationService.class);
    private static final int EXPIRATION_BATCH = 50;

    private final ReservationRepository reservations;
    private final EventInventoryRepository inventories;
    private final CatalogueClient catalogue;
    private final ReferenceGenerator references;
    private final ApplicationEventPublisher events;
    private final Clock clock;
    private final Duration paymentTimeout;

    public ReservationService(ReservationRepository reservations, EventInventoryRepository inventories,
            CatalogueClient catalogue, ReferenceGenerator references, ApplicationEventPublisher events, Clock clock,
            @Value("${reservation.payment-timeout}") Duration paymentTimeout) {
        this.reservations = reservations;
        this.inventories = inventories;
        this.catalogue = catalogue;
        this.references = references;
        this.events = events;
        this.clock = clock;
        this.paymentTimeout = paymentTimeout;
    }

    /** Bloque les places ; la réservation attend son paiement (sauf si gratuite). */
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

        LocalDateTime now = now();
        Reservation reservation = reservations.save(new Reservation(references.next(), event.id(), event.title(),
                event.startsAt(), event.venue().name(), event.venue().city(), request.customerName().trim(),
                request.customerEmail().trim().toLowerCase(), quantity, event.priceFrom(), now,
                now.plus(paymentTimeout)));

        // En attente de paiement (le service paiement prépare la session), ou gratuite et déjà confirmée.
        publish(reservation.getStatus() == ReservationStatus.PENDING_PAYMENT
                ? ReservationEvent.CREATED
                : ReservationEvent.CONFIRMED, reservation, null);
        return ReservationDto.from(reservation);
    }

    /** Annulation par le client : places remises en vente, le paiement est annulé ou remboursé. */
    @Transactional
    public ReservationDto cancel(String reference) {
        Reservation reservation = reservations.lockByReference(normalize(reference))
                .orElseThrow(() -> notFound(reference));
        if (!reservation.isActive()) {
            throw new BookingConflictException("Cette réservation est déjà annulée.");
        }
        if (!reservation.getEventStartsAt().isAfter(now())) {
            throw new BookingConflictException("L'événement a déjà eu lieu : la réservation ne peut plus être annulée.");
        }
        close(reservation, ReservationStatus.CANCELLED, "Annulée par le client");
        return ReservationDto.from(reservation);
    }

    // ------------------------------------------------------------------ événements de paiement

    @Transactional
    public void onPaymentSucceeded(String reference) {
        reservations.lockByReference(reference).ifPresent(reservation -> {
            if (reservation.getStatus() == ReservationStatus.PENDING_PAYMENT) {
                reservation.confirm();
                publish(ReservationEvent.CONFIRMED, reservation, null);
                log.info("Réservation {} confirmée (payée)", reference);
            } else {
                // Annulée/expirée entre-temps : le service paiement rembourse à réception
                // de notre RESERVATION_CANCELLED.
                log.warn("Paiement reçu pour {} au statut {}", reference, reservation.getStatus());
            }
        });
    }

    @Transactional
    public void onPaymentFailed(String reference) {
        reservations.lockByReference(reference)
                .filter(r -> r.getStatus() == ReservationStatus.PENDING_PAYMENT)
                .ifPresent(r -> {
                    releaseSeats(r);
                    r.expire(now());
                    // Le paiement est déjà FAILED côté service paiement : il ignore cet événement.
                    publish(ReservationEvent.CANCELLED, r, "Paiement non abouti");
                    log.info("Réservation {} expirée (paiement échoué)", reference);
                });
    }

    /** Appelé chaque minute par ExpirationJob. */
    @Transactional
    public int expireOverduePayments() {
        List<Reservation> overdue = reservations.lockOverdue(now(), Limit.of(EXPIRATION_BATCH));
        overdue.forEach(r -> close(r, ReservationStatus.EXPIRED, "Délai de paiement dépassé"));
        if (!overdue.isEmpty()) {
            log.info("{} réservation(s) expirée(s) faute de paiement", overdue.size());
        }
        return overdue.size();
    }

    // ------------------------------------------------------------------ lecture

    @Transactional(readOnly = true)
    public ReservationDto byReference(String reference) {
        return reservations.findByReference(normalize(reference))
                .map(ReservationDto::from)
                .orElseThrow(() -> notFound(reference));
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

    // ------------------------------------------------------------------ interne

    /** Ferme une réservation active, libère ses places et prévient le service paiement. */
    private void close(Reservation reservation, ReservationStatus status, String reason) {
        releaseSeats(reservation);
        if (status == ReservationStatus.EXPIRED) {
            reservation.expire(now());
        } else {
            reservation.cancel(now());
        }
        // Publié aussi pour une réservation gratuite : le service paiement n'a alors
        // aucun paiement à traiter, mais le client reçoit le mail d'annulation.
        publish(ReservationEvent.CANCELLED, reservation, reason);
    }

    /** Publie l'événement Kafka (envoyé après validation de la transaction). */
    private void publish(String type, Reservation r, String reason) {
        events.publishEvent(new ReservationEvent(type, r.getReference(), r.getEventTitle(), r.getCustomerEmail(),
                r.getQuantity(), r.getTotalPrice(),
                r.getStatus() == ReservationStatus.PENDING_PAYMENT ? r.getPaymentDeadline() : null, reason, now(),
                r.getCustomerName(), r.getEventStartsAt(), r.getVenueName(), r.getVenueCity()));
    }

    private void releaseSeats(Reservation reservation) {
        inventories.findForUpdate(reservation.getEventId())
                .ifPresent(inventory -> inventory.release(reservation.getQuantity()));
    }

    private CatalogueEvent upcomingEvent(long eventId) {
        CatalogueEvent event = catalogue.findEvent(eventId)
                .orElseThrow(() -> new NotFoundException("Événement introuvable : " + eventId));
        if (!event.startsAt().isAfter(now())) {
            throw new BookingConflictException("Cet événement est déjà passé.");
        }
        return event;
    }

    private EventInventory lockInventory(CatalogueEvent event) {
        inventories.createIfAbsent(event.id(), event.venue().capacity());
        return inventories.findForUpdate(event.id())
                .orElseThrow(() -> new IllegalStateException("Stock introuvable pour l'événement " + event.id()));
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }

    private static String normalize(String reference) {
        return reference.trim().toUpperCase();
    }

    private static NotFoundException notFound(String reference) {
        return new NotFoundException("Réservation introuvable : " + reference);
    }
}
