package fr.guichet.reservation.events;

import java.math.BigDecimal;
import java.time.LocalDateTime;


/**
 * Événement du topic guichet.reservations (contrat partagé avec les services paiement et notification).
 * Les champs ajoutés en fin de record (titulaire, date, lieu) servent aux mails de notification ;
 * les consommateurs ignorent les champs qu'ils ne connaissent pas.
 */
public record ReservationEvent(
        String type,
        String reference,
        String eventTitle,
        String customerEmail,
        Integer quantity,
        BigDecimal totalAmount,
        LocalDateTime paymentDeadline,
        String reason,
        LocalDateTime occurredAt,
        String customerName,
        LocalDateTime eventStartsAt,
        String venueName,
        String venueCity) {

    /** Places bloquées, en attente de paiement. */
    public static final String CREATED = "RESERVATION_CREATED";
    /** Réservation confirmée (payée, ou gratuite). */
    public static final String CONFIRMED = "RESERVATION_CONFIRMED";
    /** Réservation annulée par le client ou expirée (délai dépassé, paiement non abouti). */
    public static final String CANCELLED = "RESERVATION_CANCELLED";
}
