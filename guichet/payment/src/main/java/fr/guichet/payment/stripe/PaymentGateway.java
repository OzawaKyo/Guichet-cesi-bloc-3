package fr.guichet.payment.stripe;

import java.time.Instant;

import fr.guichet.payment.payment.Payment;

/** Prestataire de paiement (Stripe en production, simulé dans les tests). */
public interface PaymentGateway {

    CheckoutSession createCheckout(Payment payment, String successUrl, String cancelUrl, Instant expiresAt);

    SessionState retrieve(String sessionId);

    void expire(String sessionId);

    void refund(String paymentIntentId, String idempotencyKey);

    /** Session Stripe Checkout créée : identifiant et URL de la page de paiement. */
    record CheckoutSession(String id, String url) {
    }

    /** État d'une session : status open|complete|expired, paymentStatus paid|unpaid|no_payment_required. */
    record SessionState(String id, String reference, String status, String paymentStatus, String paymentIntentId,
            String url) {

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
