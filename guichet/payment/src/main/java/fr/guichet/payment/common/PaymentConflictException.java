package fr.guichet.payment.common;

/** Opération impossible dans l'état actuel du paiement. */
public class PaymentConflictException extends RuntimeException {

    public PaymentConflictException(String message) {
        super(message);
    }
}
