package fr.guichet.reservation.booking;

import java.math.BigDecimal;
import java.time.LocalDateTime;

public record ReservationDto(
        String reference,
        Long eventId,
        String eventTitle,
        LocalDateTime eventStartsAt,
        String venueName,
        String venueCity,
        String customerName,
        String customerEmail,
        int quantity,
        BigDecimal unitPrice,
        BigDecimal totalPrice,
        ReservationStatus status,
        LocalDateTime createdAt,
        LocalDateTime cancelledAt,
        LocalDateTime paymentDeadline) {

    public static ReservationDto from(Reservation r) {
        return new ReservationDto(r.getReference(), r.getEventId(), r.getEventTitle(), r.getEventStartsAt(),
                r.getVenueName(), r.getVenueCity(), r.getCustomerName(), r.getCustomerEmail(), r.getQuantity(),
                r.getUnitPrice(), r.getTotalPrice(), r.getStatus(), r.getCreatedAt(), r.getCancelledAt(),
                r.getPaymentDeadline());
    }
}
