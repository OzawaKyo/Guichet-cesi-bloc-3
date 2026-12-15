package fr.guichet.payment.payment;

public enum PaymentStatus {
    /** En attente du paiement par le client. */
    PENDING,
    PAID,
    /** Session Stripe expirée sans paiement. */
    FAILED,
    /** Réservation annulée avant paiement. */
    CANCELLED,
    /** Payé puis remboursé (annulation de la réservation). */
    REFUNDED
}
