package fr.guichet.notification.events;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.kafka.listener.DefaultErrorHandler;
import org.springframework.util.backoff.FixedBackOff;

import tools.jackson.core.JacksonException;

@Configuration
public class KafkaConfig {

    /**
     * Échec d'envoi : 5 nouvelles tentatives espacées de 5 s (le SMTP peut redémarrer),
     * puis le message est journalisé et abandonné. Un JSON illisible n'est pas réessayé.
     */
    @Bean
    DefaultErrorHandler kafkaErrorHandler() {
        DefaultErrorHandler handler = new DefaultErrorHandler(new FixedBackOff(5_000L, 5L));
        handler.addNotRetryableExceptions(JacksonException.class);
        return handler;
    }
}
