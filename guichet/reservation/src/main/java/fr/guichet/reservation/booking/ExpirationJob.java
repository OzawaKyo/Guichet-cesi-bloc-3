package fr.guichet.reservation.booking;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** Toutes les minutes : expire les réservations non payées dans le délai. */
@Component
public class ExpirationJob {

    private final ReservationService service;

    public ExpirationJob(ReservationService service) {
        this.service = service;
    }

    @Scheduled(fixedDelayString = "PT1M", initialDelayString = "PT30S")
    public void run() {
        service.expireOverduePayments();
    }
}
