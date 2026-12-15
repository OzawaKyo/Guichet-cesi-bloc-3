package fr.guichet.payment.common;

/** Stripe non configuré ou injoignable. */
public class PaymentProviderException extends RuntimeException {

    public PaymentProviderException(String message, Throwable cause) {
        super(message, cause);
    }
}
