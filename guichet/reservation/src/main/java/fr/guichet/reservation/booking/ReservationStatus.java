package fr.guichet.reservation.booking;

public enum ReservationStatus {
    /** Places bloquées, en attente du paiement (service paiement / Stripe). */
    PENDING_PAYMENT,
    CONFIRMED,
    /** Annulée par le client ou paiement refusé. */
    CANCELLED,
    /** Non payée dans le délai : places remises en vente. */
    EXPIRED
}
