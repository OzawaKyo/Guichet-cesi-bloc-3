package fr.guichet.payment.events;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Événement du topic guichet.reservations (contrat partagé avec le service réservation). */
@JsonIgnoreProperties(ignoreUnknown = true)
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
