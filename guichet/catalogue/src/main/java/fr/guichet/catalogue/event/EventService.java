package fr.guichet.catalogue.event;

import java.time.Clock;
import java.time.LocalDateTime;
import java.util.Objects;
import java.util.stream.Stream;

import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import fr.guichet.catalogue.common.NotFoundException;
import fr.guichet.catalogue.common.PageResponse;
import fr.guichet.catalogue.venue.VenueService;

@Service
@Transactional(readOnly = true)
public class EventService {

    static final int MAX_PAGE_SIZE = 50;

    private final EventRepository repository;
    private final VenueService venueService;
    private final Clock clock;

    public EventService(EventRepository repository, VenueService venueService, Clock clock) {
        this.repository = repository;
        this.venueService = venueService;
        this.clock = clock;
    }

    /**
     * Recherche paginée dans le catalogue, triée par date.
     * Par défaut, seuls les événements à venir sont renvoyés.
     */
    public PageResponse<EventDto> search(String text, EventCategory category, String city,
            boolean includePast, int page, int size) {
        LocalDateTime from = includePast ? null : LocalDateTime.now(clock);
        // Les filtres non renseignés valent null : Spring Data 4 les refuse, on les retire.
        Specification<Event> spec = Specification.allOf(Stream.of(
                EventSpecifications.matchesText(text),
                EventSpecifications.hasCategory(category),
                EventSpecifications.inCity(city),
                EventSpecifications.startsAfter(from))
                .filter(Objects::nonNull)
                .toList());
        PageRequest pageable = PageRequest.of(Math.max(page, 0), Math.min(Math.max(size, 1), MAX_PAGE_SIZE),
                Sort.by("startsAt").ascending().and(Sort.by("id")));
        return PageResponse.of(repository.findAll(spec, pageable), EventDto::from);
    }

    public EventDto findById(Long id) {
        return EventDto.from(getEntity(id));
    }

    @Transactional
    public EventDto create(EventRequest request) {
        Event event = new Event();
        apply(event, request);
        return EventDto.from(repository.save(event));
    }

    @Transactional
    public EventDto update(Long id, EventRequest request) {
        Event event = getEntity(id);
        apply(event, request);
        return EventDto.from(event);
    }

    @Transactional
    public void delete(Long id) {
        repository.delete(getEntity(id));
    }

    private Event getEntity(Long id) {
        return repository.findById(id).orElseThrow(() -> new NotFoundException("Événement", id));
    }

    private void apply(Event event, EventRequest request) {
        event.setTitle(request.title().trim());
        event.setArtist(blankToNull(request.artist()));
        event.setDescription(blankToNull(request.description()));
        event.setCategory(request.category());
        event.setStartsAt(request.startsAt());
        event.setVenue(venueService.getEntity(request.venueId()));
        event.setPriceFrom(request.priceFrom());
        event.setImageUrl(blankToNull(request.imageUrl()));
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.trim();
    }
}
