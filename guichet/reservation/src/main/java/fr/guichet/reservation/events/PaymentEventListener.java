package fr.guichet.reservation.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Component;

import fr.guichet.reservation.booking.ReservationService;
import tools.jackson.databind.json.JsonMapper;

/** Réagit aux paiements réussis / échoués publiés par le service paiement. */
@Component
public class PaymentEventListener {

    private static final Logger log = LoggerFactory.getLogger(PaymentEventListener.class);

    private final ReservationService reservations;
    private final JsonMapper json;

    public PaymentEventListener(ReservationService reservations, JsonMapper json) {
        this.reservations = reservations;
        this.json = json;
    }

    @KafkaListener(topics = Topics.PAYMENTS)
    public void onMessage(String message) {
        PaymentEvent event = json.readValue(message, PaymentEvent.class);
        log.info("Reçu {} pour {}", event.type(), event.reference());
        switch (event.type()) {
            case PaymentEvent.SUCCEEDED -> reservations.onPaymentSucceeded(event.reference());
            case PaymentEvent.FAILED -> reservations.onPaymentFailed(event.reference());
            default -> log.debug("Événement ignoré : {}", event.type());
        }
    }
}
