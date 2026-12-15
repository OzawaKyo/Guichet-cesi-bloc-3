package fr.guichet.reservation.common;

import java.time.Clock;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class ClockConfig {

    /** Horloge injectable : permet de figer « maintenant » dans les tests. */
    @Bean
    public Clock clock() {
        return Clock.systemDefaultZone();
    }
}
