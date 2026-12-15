package fr.guichet.payment.events;

import org.apache.kafka.clients.admin.NewTopic;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.kafka.config.TopicBuilder;

/** Topics Kafka échangés entre services (clé des messages = référence de réservation). */
@Configuration
public class Topics {

    /** Publié par le service réservation, consommé ici. */
    public static final String RESERVATIONS = "guichet.reservations";
    /** Publié ici, consommé par le service réservation. */
    public static final String PAYMENTS = "guichet.payments";

    @Bean
    NewTopic paymentsTopic() {
        return TopicBuilder.name(PAYMENTS).partitions(3).replicas(1).build();
    }
}
