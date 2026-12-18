package fr.guichet.payment.payment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;

import fr.guichet.payment.common.PaymentConflictException;
import fr.guichet.payment.common.PaymentProviderException;
import fr.guichet.payment.events.PaymentEvent;
import fr.guichet.payment.events.ReservationEvent;
import fr.guichet.payment.stripe.PaymentGateway;
import fr.guichet.payment.stripe.PaymentGateway.CheckoutSession;
import fr.guichet.payment.stripe.PaymentGateway.SessionState;

@ExtendWith(MockitoExtension.class)
class PaymentServiceTest {

    private static final LocalDateTime NOW = LocalDateTime.of(2027, 1, 1, 12, 0);
    private static final String REF = "G-ABCDEFGH";

    @Mock
    private PaymentRepository payments;
    @Mock
    private PaymentGateway gateway;
    @Mock
    private ApplicationEventPublisher events;

    private PaymentService service;

    @BeforeEach
    void setUp() {
        Clock clock = Clock.fixed(NOW.toInstant(ZoneOffset.UTC), ZoneId.of("UTC"));
        service = new PaymentService(payments, gateway, events, clock, "eur", "http://front/", "pk_test_1");
    }

    private static Payment pending() {
        return new Payment(REF, new BigDecimal("79.00"), "eur", "alice@example.com", "Nova Echo — 2 billets", NOW);
    }

    private static SessionState session(String status, String paymentStatus) {
        return new SessionState("cs_1", REF, status, paymentStatus, "pi_1", "cs_1_secret");
    }

    private PaymentEvent publishedEvent() {
        ArgumentCaptor<Object> captor = ArgumentCaptor.forClass(Object.class);
        verify(events).publishEvent(captor.capture());
        return (PaymentEvent) captor.getValue();
    }

    @Test
    void reservationCreatedPreparesPaymentOnce() {
        ReservationEvent created = new ReservationEvent(ReservationEvent.CREATED, REF, "Nova Echo", "alice@example.com",
                2, new BigDecimal("79.00"), NOW.plusMinutes(30), null, NOW);
        when(payments.existsByReservationReference(REF)).thenReturn(false, true);

        service.onReservationCreated(created);
        service.onReservationCreated(created); // message rejoué par Kafka : ignoré

        ArgumentCaptor<Payment> saved = ArgumentCaptor.forClass(Payment.class);
        verify(payments).save(saved.capture());
        assertThat(saved.getValue().getStatus()).isEqualTo(PaymentStatus.PENDING);
        assertThat(saved.getValue().getDescription()).isEqualTo("Nova Echo — 2 billets (G-ABCDEFGH)");
    }

    @Test
    void checkoutCreatesEmbeddedSession() {
        Payment payment = pending();
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.createCheckout(eq(payment), anyString(), any(Instant.class)))
                .thenReturn(new CheckoutSession("cs_1", "cs_1_secret"));

        EmbeddedCheckout checkout = service.startCheckout("g-abcdefgh");

        assertThat(checkout).isEqualTo(new EmbeddedCheckout("cs_1_secret", "pk_test_1"));
        assertThat(payment.getStripeSessionId()).isEqualTo("cs_1");
        verify(gateway).createCheckout(payment, "http://front/paiement/retour?ref=G-ABCDEFGH",
                NOW.toInstant(ZoneOffset.UTC).plusSeconds(31 * 60));
    }

    @Test
    void checkoutReusesOpenEmbeddedSession() {
        Payment payment = pending();
        payment.attachSession("cs_1", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.retrieve("cs_1")).thenReturn(session("open", "unpaid"));

        assertThat(service.startCheckout(REF).clientSecret()).isEqualTo("cs_1_secret");
        verify(gateway, never()).createCheckout(any(), anyString(), any());
    }

    @Test
    void checkoutReplacesLegacyHostedSession() {
        Payment payment = pending();
        payment.attachSession("cs_old", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.retrieve("cs_old"))
                .thenReturn(new SessionState("cs_old", REF, "open", "unpaid", null, null));
        when(gateway.createCheckout(eq(payment), anyString(), any(Instant.class)))
                .thenReturn(new CheckoutSession("cs_2", "cs_2_secret"));

        assertThat(service.startCheckout(REF).clientSecret()).isEqualTo("cs_2_secret");
        verify(gateway).expire("cs_old");
        assertThat(payment.getStripeSessionId()).isEqualTo("cs_2");
    }

    @Test
    void checkoutUnavailableWithoutPublishableKey() {
        Clock clock = Clock.fixed(NOW.toInstant(ZoneOffset.UTC), ZoneId.of("UTC"));
        PaymentService unconfigured = new PaymentService(payments, gateway, events, clock, "eur", "http://front", " ");

        assertThatThrownBy(() -> unconfigured.startCheckout(REF)).isInstanceOf(PaymentProviderException.class);
    }

    @Test
    void checkoutRefusedWhenPaymentNotReadyYet() {
        when(payments.lockByReference(REF)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.startCheckout(REF))
                .isInstanceOf(PaymentConflictException.class)
                .hasMessageContaining("en préparation");
    }

    @Test
    void confirmMarksPaidAndPublishesSucceeded() {
        Payment payment = pending();
        payment.attachSession("cs_1", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.retrieve("cs_1")).thenReturn(session("complete", "paid"));

        PaymentDto dto = service.confirm(REF);

        assertThat(dto.status()).isEqualTo(PaymentStatus.PAID);
        assertThat(publishedEvent().type()).isEqualTo(PaymentEvent.SUCCEEDED);
    }

    @Test
    void expiredSessionFailsPayment() {
        Payment payment = pending();
        payment.attachSession("cs_1", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.retrieve("cs_1")).thenReturn(session("expired", "unpaid"));

        assertThat(service.confirm(REF).status()).isEqualTo(PaymentStatus.FAILED);
        assertThat(publishedEvent().type()).isEqualTo(PaymentEvent.FAILED);
    }

    @Test
    void cancellingAPaidReservationRefunds() {
        Payment payment = pending();
        payment.markPaid("pi_1", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));

        service.onReservationCancelled(new ReservationEvent(ReservationEvent.CANCELLED, REF, null, null, null, null,
                null, "Annulée par le client", NOW));

        verify(gateway).refund("pi_1", "refund-G-ABCDEFGH");
        assertThat(payment.getStatus()).isEqualTo(PaymentStatus.REFUNDED);
        assertThat(publishedEvent().type()).isEqualTo(PaymentEvent.REFUNDED);
    }

    @Test
    void cancellingAnUnpaidReservationExpiresTheSession() {
        Payment payment = pending();
        payment.attachSession("cs_1", NOW);
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));
        when(gateway.retrieve("cs_1")).thenReturn(session("open", "unpaid"));

        service.onReservationCancelled(new ReservationEvent(ReservationEvent.CANCELLED, REF, null, null, null, null,
                null, "Expirée", NOW));

        verify(gateway).expire("cs_1");
        verify(gateway, never()).refund(anyString(), anyString());
        assertThat(payment.getStatus()).isEqualTo(PaymentStatus.CANCELLED);
    }

    @Test
    void lateWebhookPaymentAfterCancellationIsRefunded() {
        Payment payment = pending();
        payment.attachSession("cs_1", NOW);
        payment.changeStatus(PaymentStatus.CANCELLED, NOW);
        when(gateway.retrieve("cs_1")).thenReturn(session("complete", "paid"));
        when(payments.lockByReference(REF)).thenReturn(Optional.of(payment));

        service.syncWithStripe("cs_1");

        verify(gateway).refund("pi_1", "refund-G-ABCDEFGH");
        assertThat(payment.getStatus()).isEqualTo(PaymentStatus.REFUNDED);
    }
}
