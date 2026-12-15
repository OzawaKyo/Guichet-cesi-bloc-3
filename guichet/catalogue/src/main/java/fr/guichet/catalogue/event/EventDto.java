package fr.guichet.catalogue.event;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import fr.guichet.catalogue.venue.VenueDto;

public record EventDto(
        Long id,
        String title,
        String artist,
        String description,
        EventCategory category,
        String categoryLabel,
        LocalDateTime startsAt,
        VenueDto venue,
        BigDecimal priceFrom,
        String imageUrl) {

    public static EventDto from(Event event) {
        return new EventDto(event.getId(), event.getTitle(), event.getArtist(), event.getDescription(),
                event.getCategory(), event.getCategory().getLabel(), event.getStartsAt(),
                VenueDto.from(event.getVenue()), event.getPriceFrom(), event.getImageUrl());
    }
}
