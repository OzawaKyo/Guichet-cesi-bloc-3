package fr.guichet.payment.stripe;

import java.math.BigDecimal;
import java.time.Instant;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import com.stripe.StripeClient;
import com.stripe.exception.StripeException;
import com.stripe.model.checkout.Session;
import com.stripe.net.RequestOptions;
import com.stripe.param.RefundCreateParams;
import com.stripe.param.checkout.SessionCreateParams;

import fr.guichet.payment.common.PaymentProviderException;
import fr.guichet.payment.payment.Payment;

/** Implémentation Stripe Checkout, en mode intégré au site (embedded). */
@Component
public class StripeGateway implements PaymentGateway {

    private final StripeClient client;
    private final String currency;

    public StripeGateway(@Value("${payment.stripe.secret-key}") String secretKey,
            @Value("${payment.currency}") String currency) {
        this.client = secretKey == null || secretKey.isBlank() ? null : new StripeClient(secretKey);
        this.currency = currency;
    }

    @Override
    public CheckoutSession createCheckout(Payment payment, String returnUrl, Instant expiresAt) {
        SessionCreateParams params = SessionCreateParams.builder()
                .setMode(SessionCreateParams.Mode.PAYMENT)
                // Formulaire Stripe affiché dans une iframe du site, sans changer de page.
                .setUiMode(SessionCreateParams.UiMode.EMBEDDED_PAGE)
                // Carte, Apple Pay, Google Pay… restent dans le site ; seuls les moyens
                // de paiement à redirection (virement bancaire…) passent par returnUrl.
                .setRedirectOnCompletion(SessionCreateParams.RedirectOnCompletion.IF_REQUIRED)
                .setReturnUrl(returnUrl)
                .setClientReferenceId(payment.getReservationReference())
                .putMetadata("reservation_reference", payment.getReservationReference())
                .setCustomerEmail(payment.getCustomerEmail())
                .setLocale(SessionCreateParams.Locale.FR)
                .setExpiresAt(expiresAt.getEpochSecond())
                // Aux couleurs du site (noir et blanc).
                .setBrandingSettings(SessionCreateParams.BrandingSettings.builder()
                        .setDisplayName("Guichet")
                        .setBackgroundColor("#0f0f0f")
                        .setButtonColor("#f4f3f0")
                        .setBorderStyle(SessionCreateParams.BrandingSettings.BorderStyle.ROUNDED)
                        .setFontFamily(SessionCreateParams.BrandingSettings.FontFamily.INTER)
                        .build())
                .addLineItem(SessionCreateParams.LineItem.builder()
                        .setQuantity(1L)
                        .setPriceData(SessionCreateParams.LineItem.PriceData.builder()
                                .setCurrency(currency)
                                .setUnitAmount(toCents(payment.getAmount()))
                                .setProductData(SessionCreateParams.LineItem.PriceData.ProductData.builder()
                                        .setName(payment.getDescription())
                                        .build())
                                .build())
                        .build())
                .build();
        // Clé d'idempotence : un double clic ne crée pas deux sessions identiques.
        RequestOptions options = RequestOptions.builder()
                .setIdempotencyKey("embedded-" + payment.getReservationReference() + "-" + expiresAt.getEpochSecond())
                .build();
        try {
            Session session = stripe().v1().checkout().sessions().create(params, options);
            return new CheckoutSession(session.getId(), session.getClientSecret());
        } catch (StripeException ex) {
            throw new PaymentProviderException("création de session : " + ex.getMessage(), ex);
        }
    }

    @Override
    public SessionState retrieve(String sessionId) {
        try {
            Session s = stripe().v1().checkout().sessions().retrieve(sessionId);
            return new SessionState(s.getId(), s.getClientReferenceId(), s.getStatus(), s.getPaymentStatus(),
                    s.getPaymentIntent(), s.getClientSecret());
        } catch (StripeException ex) {
            throw new PaymentProviderException("lecture de session : " + ex.getMessage(), ex);
        }
    }

    @Override
    public void expire(String sessionId) {
        try {
            stripe().v1().checkout().sessions().expire(sessionId);
        } catch (StripeException ex) {
            throw new PaymentProviderException("expiration de session : " + ex.getMessage(), ex);
        }
    }

    @Override
    public void refund(String paymentIntentId, String idempotencyKey) {
        try {
            stripe().v1().refunds().create(
                    RefundCreateParams.builder().setPaymentIntent(paymentIntentId).build(),
                    RequestOptions.builder().setIdempotencyKey(idempotencyKey).build());
        } catch (StripeException ex) {
            throw new PaymentProviderException("remboursement : " + ex.getMessage(), ex);
        }
    }

    private StripeClient stripe() {
        if (client == null) {
            throw new PaymentProviderException("STRIPE_SECRET_KEY n'est pas configurée", null);
        }
        return client;
    }

    static long toCents(BigDecimal amount) {
        return amount.movePointRight(2).longValueExact();
    }
}
