package fr.guichet.notification.events;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/**
 * Événement du topic guichet.reservations (contrat publié par le service réservation).
 * customerName, eventStartsAt, venueName et venueCity peuvent manquer sur les anciens messages.
 */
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
        LocalDateTime occurredAt,
        String customerName,
        LocalDateTime eventStartsAt,
        String venueName,
        String venueCity) {

    public static final String CREATED = "RESERVATION_CREATED";
    public static final String CONFIRMED = "RESERVATION_CONFIRMED";
    public static final String CANCELLED = "RESERVATION_CANCELLED";
}
