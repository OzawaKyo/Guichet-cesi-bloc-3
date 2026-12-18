package fr.guichet.payment.payment;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDateTime;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import fr.guichet.payment.common.NotFoundException;
import fr.guichet.payment.common.PaymentConflictException;
import fr.guichet.payment.common.PaymentProviderException;
import fr.guichet.payment.events.PaymentEvent;
import fr.guichet.payment.events.ReservationEvent;
import fr.guichet.payment.stripe.PaymentGateway;
import fr.guichet.payment.stripe.PaymentGateway.SessionState;

@Service
public class PaymentService {

    private static final Logger log = LoggerFactory.getLogger(PaymentService.class);
    /** Stripe impose une expiration de session d'au moins 30 minutes. */
    private static final Duration SESSION_TTL = Duration.ofMinutes(31);

    private final PaymentRepository payments;
    private final PaymentGateway gateway;
    private final ApplicationEventPublisher events;
    private final Clock clock;
    private final String currency;
    private final String frontUrl;
    private final String publishableKey;

    public PaymentService(PaymentRepository payments, PaymentGateway gateway, ApplicationEventPublisher events,
            Clock clock, @Value("${payment.currency}") String currency,
            @Value("${payment.front-url}") String frontUrl,
            @Value("${payment.stripe.publishable-key}") String publishableKey) {
        this.payments = payments;
        this.gateway = gateway;
        this.events = events;
        this.clock = clock;
        this.currency = currency;
        this.frontUrl = frontUrl.replaceAll("/+$", "");
        this.publishableKey = publishableKey == null ? "" : publishableKey.trim();
    }

    // ------------------------------------------------------------------ Kafka

    /** Nouvelle réservation à payer : on prépare le paiement (idempotent). */
    @Transactional
    public void onReservationCreated(ReservationEvent event) {
        if (payments.existsByReservationReference(event.reference())) {
            return;
        }
        String description = event.eventTitle() + " — " + event.quantity() + " billet"
                + (event.quantity() > 1 ? "s" : "") + " (" + event.reference() + ")";
        payments.save(new Payment(event.reference(), event.totalAmount(), currency, event.customerEmail(),
                truncate(description, 255), now()));
    }

    /** Réservation annulée ou expirée : on ferme la session, ou on rembourse si déjà payé. */
    @Transactional
    public void onReservationCancelled(ReservationEvent event) {
        payments.lockByReference(event.reference()).ifPresent(payment -> {
            if (payment.getStatus() == PaymentStatus.PENDING && payment.getStripeSessionId() != null) {
                SessionState state = gateway.retrieve(payment.getStripeSessionId());
                if (state.paid()) {
                    // Payé juste avant l'annulation : on enregistre puis on rembourse.
                    payment.markPaid(state.paymentIntentId(), now());
                } else if (state.open()) {
                    gateway.expire(state.id());
                }
            }
            switch (payment.getStatus()) {
                case PENDING -> payment.changeStatus(PaymentStatus.CANCELLED, now());
                case PAID -> refund(payment, "Réservation annulée");
                default -> { /* déjà terminé */ }
            }
        });
    }

    // ------------------------------------------------------------------ API

    /**
     * Ouvre (ou réutilise) une session Stripe Checkout intégrée et renvoie de quoi
     * afficher le formulaire de paiement dans le site.
     */
    @Transactional
    public EmbeddedCheckout startCheckout(String reference) {
        if (publishableKey.isBlank()) {
            throw new PaymentProviderException("STRIPE_PUBLISHABLE_KEY n'est pas configurée", null);
        }
        Payment payment = payments.lockByReference(normalize(reference))
                .orElseThrow(() -> new PaymentConflictException(
                        "Le paiement de cette réservation est en préparation, réessayez dans un instant."));
        if (payment.getStatus() != PaymentStatus.PENDING) {
            throw new PaymentConflictException(switch (payment.getStatus()) {
                case PAID -> "Cette réservation est déjà payée.";
                case REFUNDED -> "Cette réservation a été remboursée.";
                default -> "Cette réservation n'est plus payable.";
            });
        }
        if (payment.getStripeSessionId() != null) {
            SessionState state = gateway.retrieve(payment.getStripeSessionId());
            if (state.paid()) {
                apply(payment, state);
                throw new PaymentConflictException("Cette réservation est déjà payée.");
            }
            if (state.open()) {
                if (state.clientSecret() != null) {
                    return new EmbeddedCheckout(state.clientSecret(), publishableKey);
                }
                // Ancienne session « page Stripe » (sans secret client) : on la ferme.
                gateway.expire(state.id());
            }
        }
        PaymentGateway.CheckoutSession session = gateway.createCheckout(payment,
                frontUrl + "/paiement/retour?ref=" + payment.getReservationReference(),
                clock.instant().plus(SESSION_TTL));
        payment.attachSession(session.id(), now());
        return new EmbeddedCheckout(session.clientSecret(), publishableKey);
    }

    /** Retour du client après Stripe : on relit l'état de la session chez Stripe. */
    @Transactional
    public PaymentDto confirm(String reference) {
        Payment payment = payments.lockByReference(normalize(reference))
                .orElseThrow(() -> new NotFoundException("Paiement introuvable : " + reference));
        if (payment.getStripeSessionId() != null && payment.getStatus() == PaymentStatus.PENDING) {
            apply(payment, gateway.retrieve(payment.getStripeSessionId()));
        }
        return PaymentDto.from(payment);
    }

    /** Appelé par le webhook Stripe. */
    @Transactional
    public void syncWithStripe(String sessionId) {
        SessionState state = gateway.retrieve(sessionId);
        if (state.reference() == null) {
            return;
        }
        payments.lockByReference(state.reference())
                .filter(p -> sessionId.equals(p.getStripeSessionId()))
                .ifPresent(p -> apply(p, state));
    }

    @Transactional(readOnly = true)
    public PaymentDto get(String reference) {
        return payments.findByReservationReference(normalize(reference))
                .map(PaymentDto::from)
                .orElseThrow(() -> new NotFoundException("Paiement introuvable : " + reference));
    }

    // ------------------------------------------------------------------ interne

    /** Applique l'état Stripe au paiement et publie l'événement correspondant (idempotent). */
    private void apply(Payment payment, SessionState state) {
        if (state.paid()) {
            switch (payment.getStatus()) {
                case PENDING -> {
                    payment.markPaid(state.paymentIntentId(), now());
                    publish(PaymentEvent.SUCCEEDED, payment, null);
                }
                case CANCELLED -> {
                    // Paiement arrivé après l'annulation de la réservation : remboursement.
                    payment.markPaid(state.paymentIntentId(), now());
                    refund(payment, "Paiement reçu après l'annulation de la réservation");
                }
                default -> { /* déjà traité */ }
            }
        } else if (state.expired() && payment.getStatus() == PaymentStatus.PENDING) {
            payment.changeStatus(PaymentStatus.FAILED, now());
            publish(PaymentEvent.FAILED, payment, "Session de paiement expirée");
        }
    }

    private void refund(Payment payment, String reason) {
        gateway.refund(payment.getStripePaymentIntentId(), "refund-" + payment.getReservationReference());
        payment.changeStatus(PaymentStatus.REFUNDED, now());
        publish(PaymentEvent.REFUNDED, payment, reason);
        log.info("Remboursé {} : {}", payment.getReservationReference(), reason);
    }

    private void publish(String type, Payment payment, String reason) {
        events.publishEvent(new PaymentEvent(type, payment.getReservationReference(), payment.getAmount(), reason,
                now()));
    }

    private LocalDateTime now() {
        return LocalDateTime.now(clock);
    }

    private static String normalize(String reference) {
        return reference.trim().toUpperCase();
    }

    private static String truncate(String value, int max) {
        return value.length() <= max ? value : value.substring(0, max);
    }
}
