package fr.guichet.notification;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.kafka.listener.DefaultErrorHandler;

import fr.guichet.notification.mail.NotificationProperties;

/** Le contexte démarre sans Kafka ni SMTP (les listeners ne sont pas lancés). */
@SpringBootTest(properties = "spring.kafka.listener.auto-startup=false")
class NotificationApplicationTests {

    @Autowired
    private NotificationProperties properties;
    @Autowired
    private DefaultErrorHandler errorHandler;

    @Test
    void contextLoads() {
        assertThat(properties.frontUrl()).isEqualTo("http://localhost:4200");
        assertThat(properties.from()).contains("billetterie@guichet.local");
        assertThat(errorHandler).isNotNull();
    }
}
