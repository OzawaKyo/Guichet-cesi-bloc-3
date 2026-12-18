package fr.guichet.payment.stripe;

import java.time.Instant;

import fr.guichet.payment.payment.Payment;

/** Prestataire de paiement (Stripe en production, simulé dans les tests). */
public interface PaymentGateway {

    /**
     * Crée une session Stripe Checkout intégrée au site (ui_mode embedded_page).
     * returnUrl ne sert que pour les moyens de paiement qui imposent une redirection.
     */
    CheckoutSession createCheckout(Payment payment, String returnUrl, Instant expiresAt);

    SessionState retrieve(String sessionId);

    void expire(String sessionId);

    void refund(String paymentIntentId, String idempotencyKey);

    /** Session Stripe Checkout créée : identifiant et secret client (affichage du formulaire dans le site). */
    record CheckoutSession(String id, String clientSecret) {
    }

    /** État d'une session : status open|complete|expired, paymentStatus paid|unpaid|no_payment_required. */
    record SessionState(String id, String reference, String status, String paymentStatus, String paymentIntentId,
            String clientSecret) {

        public boolean paid() {
            return "paid".equals(paymentStatus);
        }

        public boolean open() {
            return "open".equals(status);
        }

        public boolean expired() {
            return "expired".equals(status);
        }
    }
}
