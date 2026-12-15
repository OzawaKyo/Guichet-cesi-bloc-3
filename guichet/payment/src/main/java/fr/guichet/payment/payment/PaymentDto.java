package fr.guichet.payment.payment;

import java.math.BigDecimal;
import java.time.LocalDateTime;

public record PaymentDto(String reservationReference, BigDecimal amount, String currency, PaymentStatus status,
        LocalDateTime updatedAt) {

    public static PaymentDto from(Payment p) {
        return new PaymentDto(p.getReservationReference(), p.getAmount(), p.getCurrency(), p.getStatus(),
                p.getUpdatedAt());
    }
}
