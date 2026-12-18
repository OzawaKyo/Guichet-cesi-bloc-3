package fr.guichet.notification.mail;

import java.nio.charset.StandardCharsets;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Component;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import jakarta.mail.MessagingException;
import jakarta.mail.internet.MimeMessage;

/**
 * Envoi SMTP. Chaque tentative est comptée dans notification_emails_total{type, result}
 * (result = sent | failed) : c'est le SLI du service dans Grafana.
 */
@Component
public class Mailer {

    private static final Logger log = LoggerFactory.getLogger(Mailer.class);

    private final JavaMailSender sender;
    private final NotificationProperties properties;
    private final MeterRegistry meters;

    public Mailer(JavaMailSender sender, NotificationProperties properties, MeterRegistry meters) {
        this.sender = sender;
        this.properties = properties;
        this.meters = meters;
    }

    public void send(String type, String to, Email email) {
        try {
            MimeMessage message = sender.createMimeMessage();
            // multipart : version texte + HTML, le client mail choisit.
            MimeMessageHelper helper = new MimeMessageHelper(message, true, StandardCharsets.UTF_8.name());
            helper.setFrom(properties.from());
            helper.setTo(to);
            helper.setSubject(email.subject());
            helper.setText(email.text(), email.html());
            sender.send(message);
            count(type, "sent");
            log.info("Mail {} envoyé à {}", type, mask(to));
        } catch (MessagingException | MailException ex) {
            count(type, "failed");
            log.warn("Échec d'envoi du mail {} à {} : {}", type, mask(to), ex.getMessage());
            throw new MailDeliveryException("Envoi du mail " + type + " impossible", ex);
        }
    }

    private void count(String type, String result) {
        Counter.builder("notification.emails")
                .description("Mails envoyés aux clients")
                .tag("type", type)
                .tag("result", result)
                .register(meters)
                .increment();
    }

    /** a***@example.com : pas d'adresse complète dans les logs. */
    static String mask(String email) {
        int at = email.indexOf('@');
        return at <= 1 ? "***" + email.substring(Math.max(at, 0)) : email.charAt(0) + "***" + email.substring(at);
    }
}
