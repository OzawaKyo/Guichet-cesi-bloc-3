package fr.guichet.payment.payment;

/**
 * Ce dont le front a besoin pour afficher Stripe Checkout dans la page :
 * le secret client de la session et la clé publique Stripe (pk_test_...).
 */
public record EmbeddedCheckout(String clientSecret, String publishableKey) {
}
