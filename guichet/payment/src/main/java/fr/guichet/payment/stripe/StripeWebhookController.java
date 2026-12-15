package fr.guichet.payment.stripe;

import java.util.Set;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RestController;

import com.stripe.exception.SignatureVerificationException;
import com.stripe.model.Event;
import com.stripe.model.StripeObject;
import com.stripe.model.checkout.Session;
import com.stripe.net.Webhook;

import fr.guichet.payment.payment.PaymentService;

/**
 * Webhooks Stripe (optionnels). La signature est vérifiée avec STRIPE_WEBHOOK_SECRET ;
 * on relit ensuite la session chez Stripe plutôt que de faire confiance au contenu reçu.
 */
@RestController
public class StripeWebhookController {

    private static final Logger log = LoggerFactory.getLogger(StripeWebhookController.class);
    private static final Set<String> HANDLED = Set.of("checkout.session.completed",
            "checkout.session.async_payment_succeeded", "checkout.session.async_payment_failed",
            "checkout.session.expired");

    private final PaymentService payments;
    private final String webhookSecret;

    public StripeWebhookController(PaymentService payments,
            @Value("${payment.stripe.webhook-secret}") String webhookSecret) {
        this.payments = payments;
        this.webhookSecret = webhookSecret;
    }

    @PostMapping("/api/payments/webhook")
    public ResponseEntity<Void> handle(@RequestBody String payload,
            @RequestHeader(name = "Stripe-Signature", required = false) String signature) {
        if (webhookSecret == null || webhookSecret.isBlank()) {
            return ResponseEntity.notFound().build();
        }
        Event event;
        try {
            event = Webhook.constructEvent(payload, signature, webhookSecret);
        } catch (SignatureVerificationException | IllegalArgumentException ex) {
            log.warn("Webhook Stripe rejeté : signature invalide");
            return ResponseEntity.badRequest().build();
        }
        if (HANDLED.contains(event.getType())) {
            StripeObject object = event.getDataObjectDeserializer().getObject()
                    .orElseGet(() -> deserializeUnsafe(event));
            if (object instanceof Session session) {
                payments.syncWithStripe(session.getId());
            }
        }
        return ResponseEntity.ok().build();
    }

    private static StripeObject deserializeUnsafe(Event event) {
        try {
            return event.getDataObjectDeserializer().deserializeUnsafe();
        } catch (Exception ex) {
            return null;
        }
    }
}
