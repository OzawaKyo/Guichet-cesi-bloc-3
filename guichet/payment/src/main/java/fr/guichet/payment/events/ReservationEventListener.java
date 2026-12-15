package fr.guichet.payment.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Component;

import fr.guichet.payment.payment.PaymentService;
import tools.jackson.databind.json.JsonMapper;

/** Réagit aux réservations créées / annulées. */
@Component
public class ReservationEventListener {

    private static final Logger log = LoggerFactory.getLogger(ReservationEventListener.class);

    private final PaymentService payments;
    private final JsonMapper json;

    public ReservationEventListener(PaymentService payments, JsonMapper json) {
        this.payments = payments;
        this.json = json;
    }

    @KafkaListener(topics = Topics.RESERVATIONS)
    public void onMessage(String message) {
        ReservationEvent event = json.readValue(message, ReservationEvent.class);
        log.info("Reçu {} pour {}", event.type(), event.reference());
        switch (event.type()) {
            case ReservationEvent.CREATED -> payments.onReservationCreated(event);
            case ReservationEvent.CANCELLED -> payments.onReservationCancelled(event);
            default -> log.debug("Événement ignoré : {}", event.type());
        }
    }
}
