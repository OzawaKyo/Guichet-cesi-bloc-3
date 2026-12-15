package fr.guichet.reservation.events;

import org.apache.kafka.clients.admin.NewTopic;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.kafka.config.TopicBuilder;

/** Topics Kafka échangés entre services (clé des messages = référence de réservation). */
@Configuration
public class Topics {

    /** Publié ici, consommé par le service paiement. */
    public static final String RESERVATIONS = "guichet.reservations";
    /** Publié par le service paiement, consommé ici. */
    public static final String PAYMENTS = "guichet.payments";

    @Bean
    NewTopic reservationsTopic() {
        return TopicBuilder.name(RESERVATIONS).partitions(3).replicas(1).build();
    }
}
