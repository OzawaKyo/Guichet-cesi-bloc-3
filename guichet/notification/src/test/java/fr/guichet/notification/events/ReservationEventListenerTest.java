package fr.guichet.notification.events;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Properties;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import fr.guichet.notification.mail.MailDeliveryException;
import fr.guichet.notification.mail.MailTemplates;
import fr.guichet.notification.mail.Mailer;
import fr.guichet.notification.mail.NotificationProperties;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;
import tools.jackson.databind.json.JsonMapper;

class ReservationEventListenerTest {

    private static final String CONFIRMED = """
            {"type":"RESERVATION_CONFIRMED","reference":"G-ABCDEFGH","eventTitle":"Nova Echo",
             "customerEmail":"alice@example.com","quantity":2,"totalAmount":79.00,"paymentDeadline":null,
             "reason":null,"occurredAt":"2027-01-01T12:00:00","customerName":"Alice",
             "eventStartsAt":"2027-03-12T20:30:00","venueName":"Zénith","venueCity":"Paris","futureField":1}
            """;

    private JavaMailSender sender;
    private SimpleMeterRegistry meters;
    private ReservationEventListener listener;

    @BeforeEach
    void setUp() {
        sender = mock(JavaMailSender.class);
        when(sender.createMimeMessage()).thenAnswer(inv -> new MimeMessage(Session.getInstance(new Properties())));
        meters = new SimpleMeterRegistry();
        NotificationProperties properties = new NotificationProperties("Guichet <billetterie@guichet.local>",
                "http://front.test");
        listener = new ReservationEventListener(new MailTemplates(properties),
                new Mailer(sender, properties, meters), JsonMapper.builder().build());
    }

    private double count(String result) {
        var counter = meters.find("notification.emails").tag("type", "RESERVATION_CONFIRMED")
                .tag("result", result).counter();
        return counter == null ? 0 : counter.count();
    }

    @Test
    void sendsMailToCustomerAndCountsIt() throws Exception {
        listener.onMessage(CONFIRMED);

        ArgumentCaptor<MimeMessage> captor = ArgumentCaptor.forClass(MimeMessage.class);
        verify(sender).send(captor.capture());
        MimeMessage sent = captor.getValue();
        assertThat(sent.getAllRecipients()[0].toString()).isEqualTo("alice@example.com");
        assertThat(sent.getFrom()[0].toString()).contains("billetterie@guichet.local");
        assertThat(sent.getSubject()).isEqualTo("Vos billets sont confirmés · Nova Echo");
        assertThat(count("sent")).isEqualTo(1);
    }

    @Test
    void smtpFailureIsCountedAndRethrownForRetry() {
        doThrow(new MailSendException("SMTP indisponible")).when(sender).send(any(MimeMessage.class));

        assertThatThrownBy(() -> listener.onMessage(CONFIRMED)).isInstanceOf(MailDeliveryException.class);
        assertThat(count("failed")).isEqualTo(1);
        assertThat(count("sent")).isZero();
    }

    @Test
    void ignoresEventsWithoutMailOrAddress() {
        listener.onMessage("""
                {"type":"RESERVATION_ARCHIVED","reference":"G-1","customerEmail":"alice@example.com"}
                """);
        listener.onMessage("""
                {"type":"RESERVATION_CONFIRMED","reference":"G-1","eventTitle":"X","customerEmail":null}
                """);

        verify(sender, never()).send(any(MimeMessage.class));
    }
}
