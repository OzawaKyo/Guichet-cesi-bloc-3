package fr.guichet.reservation.booking;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "reservation")
public class Reservation {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true, length = 12)
    private String reference;

    @Column(name = "event_id", nullable = false)
    private Long eventId;

    @Column(name = "event_title", nullable = false)
    private String eventTitle;

    @Column(name = "event_starts_at", nullable = false)
    private LocalDateTime eventStartsAt;

    @Column(name = "venue_name", nullable = false)
    private String venueName;

    @Column(name = "venue_city", nullable = false)
    private String venueCity;

    @Column(name = "customer_name", nullable = false)
    private String customerName;

    @Column(name = "customer_email", nullable = false)
    private String customerEmail;

    @Column(nullable = false)
    private int quantity;

    @Column(name = "unit_price", nullable = false)
    private BigDecimal unitPrice;

    @Column(name = "total_price", nullable = false)
    private BigDecimal totalPrice;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private ReservationStatus status;

    @Column(name = "created_at", nullable = false)
    private LocalDateTime createdAt;

    @Column(name = "cancelled_at")
    private LocalDateTime cancelledAt;

    @Column(name = "payment_deadline")
    private LocalDateTime paymentDeadline;

    protected Reservation() {
    }

    public Reservation(String reference, Long eventId, String eventTitle, LocalDateTime eventStartsAt,
            String venueName, String venueCity, String customerName, String customerEmail, int quantity,
            BigDecimal unitPrice, LocalDateTime createdAt, LocalDateTime paymentDeadline) {
        this.reference = reference;
        this.eventId = eventId;
        this.eventTitle = eventTitle;
        this.eventStartsAt = eventStartsAt;
        this.venueName = venueName;
        this.venueCity = venueCity;
        this.customerName = customerName;
        this.customerEmail = customerEmail;
        this.quantity = quantity;
        this.unitPrice = unitPrice;
        this.totalPrice = unitPrice.multiply(BigDecimal.valueOf(quantity));
        this.createdAt = createdAt;
        // Gratuit : rien à payer, la réservation est confirmée tout de suite.
        if (totalPrice.signum() == 0) {
            this.status = ReservationStatus.CONFIRMED;
        } else {
            this.status = ReservationStatus.PENDING_PAYMENT;
            this.paymentDeadline = paymentDeadline;
        }
    }

    public boolean isActive() {
        return status == ReservationStatus.PENDING_PAYMENT || status == ReservationStatus.CONFIRMED;
    }

    public void confirm() {
        this.status = ReservationStatus.CONFIRMED;
        this.paymentDeadline = null;
    }

    public void cancel(LocalDateTime now) {
        close(ReservationStatus.CANCELLED, now);
    }

    public void expire(LocalDateTime now) {
        close(ReservationStatus.EXPIRED, now);
    }

    private void close(ReservationStatus finalStatus, LocalDateTime now) {
        this.status = finalStatus;
        this.cancelledAt = now;
        this.paymentDeadline = null;
    }

    public Long getId() { return id; }
    public String getReference() { return reference; }
    public Long getEventId() { return eventId; }
    public String getEventTitle() { return eventTitle; }
    public LocalDateTime getEventStartsAt() { return eventStartsAt; }
    public String getVenueName() { return venueName; }
    public String getVenueCity() { return venueCity; }
    public String getCustomerName() { return customerName; }
    public String getCustomerEmail() { return customerEmail; }
    public int getQuantity() { return quantity; }
    public BigDecimal getUnitPrice() { return unitPrice; }
    public BigDecimal getTotalPrice() { return totalPrice; }
    public ReservationStatus getStatus() { return status; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public LocalDateTime getCancelledAt() { return cancelledAt; }
    public LocalDateTime getPaymentDeadline() { return paymentDeadline; }
}
