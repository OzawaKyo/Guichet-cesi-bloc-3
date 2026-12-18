package fr.guichet.notification.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Component;

import fr.guichet.notification.mail.Mailer;
import fr.guichet.notification.mail.MailTemplates;
import tools.jackson.databind.json.JsonMapper;

/** Envoie un mail au client à chaque étape de sa réservation. */
@Component
public class ReservationEventListener {

    private static final Logger log = LoggerFactory.getLogger(ReservationEventListener.class);

    private final MailTemplates templates;
    private final Mailer mailer;
    private final JsonMapper json;

    public ReservationEventListener(MailTemplates templates, Mailer mailer, JsonMapper json) {
        this.templates = templates;
        this.mailer = mailer;
        this.json = json;
    }

    /**
     * Une exception (SMTP indisponible…) fait rejouer le message par le gestionnaire
     * d'erreurs Kafka (voir KafkaConfig), donc le mail n'est pas perdu.
     */
    @KafkaListener(topics = Topics.RESERVATIONS)
    public void onMessage(String message) {
        ReservationEvent event = json.readValue(message, ReservationEvent.class);
        if (event.customerEmail() == null || event.customerEmail().isBlank()) {
            log.warn("{} pour {} sans adresse mail : rien à envoyer", event.type(), event.reference());
            return;
        }
        templates.render(event).ifPresentOrElse(
                email -> mailer.send(event.type(), event.customerEmail(), email),
                () -> log.debug("Événement sans mail : {}", event.type()));
    }
}
