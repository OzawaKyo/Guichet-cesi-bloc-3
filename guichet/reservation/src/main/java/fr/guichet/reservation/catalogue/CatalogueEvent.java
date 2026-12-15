package fr.guichet.reservation.catalogue;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Sous-ensemble de l'événement renvoyé par GET /api/events/{id} du service catalogue. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record CatalogueEvent(Long id, String title, LocalDateTime startsAt, BigDecimal priceFrom, Venue venue) {

    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Venue(String name, String city, Integer capacity) {
    }
}
