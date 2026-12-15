package fr.guichet.reservation.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

import tools.jackson.databind.json.JsonMapper;

/**
 * Envoie les ReservationEvent sur Kafka une fois la transaction validée :
 * on ne publie jamais un changement qui a été annulé en base.
 */
@Component
public class ReservationEventPublisher {

    private static final Logger log = LoggerFactory.getLogger(ReservationEventPublisher.class);

    private final KafkaTemplate<String, String> kafka;
    private final JsonMapper json;

    public ReservationEventPublisher(KafkaTemplate<String, String> kafka, JsonMapper json) {
        this.kafka = kafka;
        this.json = json;
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    public void publish(ReservationEvent event) {
        kafka.send(Topics.RESERVATIONS, event.reference(), json.writeValueAsString(event))
                .whenComplete((result, error) -> {
                    if (error != null) {
                        log.error("Échec d'envoi Kafka de {} pour {}", event.type(), event.reference(), error);
                    } else {
                        log.info("Publié {} pour {}", event.type(), event.reference());
                    }
                });
    }
}
