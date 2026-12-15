package fr.guichet.reservation.events;

import java.math.BigDecimal;
import java.time.LocalDateTime;


/** Événement du topic guichet.reservations (contrat partagé avec le service paiement). */
public record ReservationEvent(
        String type,
        String reference,
        String eventTitle,
        String customerEmail,
        Integer quantity,
        BigDecimal totalAmount,
        LocalDateTime paymentDeadline,
        String reason,
        LocalDateTime occurredAt) {

    public static final String CREATED = "RESERVATION_CREATED";
    public static final String CANCELLED = "RESERVATION_CANCELLED";
}
