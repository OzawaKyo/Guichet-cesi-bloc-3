package fr.guichet.reservation.events;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Événement du topic guichet.payments (contrat partagé avec le service paiement). */
@JsonIgnoreProperties(ignoreUnknown = true)
public record PaymentEvent(String type, String reference, BigDecimal amount, String reason, LocalDateTime occurredAt) {

    public static final String SUCCEEDED = "PAYMENT_SUCCEEDED";
    public static final String FAILED = "PAYMENT_FAILED";
    public static final String REFUNDED = "PAYMENT_REFUNDED";
}
