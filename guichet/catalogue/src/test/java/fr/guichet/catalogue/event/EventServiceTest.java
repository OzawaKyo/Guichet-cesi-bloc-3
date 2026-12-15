package fr.guichet.catalogue.event;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;

import fr.guichet.catalogue.common.NotFoundException;
import fr.guichet.catalogue.common.PageResponse;
import fr.guichet.catalogue.venue.Venue;
import fr.guichet.catalogue.venue.VenueService;

class EventServiceTest {

    private EventRepository repository;
    private VenueService venueService;
    private EventService service;

    @BeforeEach
    void setUp() {
        repository = mock(EventRepository.class);
        venueService = mock(VenueService.class);
        Clock clock = Clock.fixed(Instant.parse("2027-01-01T00:00:00Z"), ZoneOffset.UTC);
        service = new EventService(repository, venueService, clock);
    }

    @Test
    void search_limite_la_taille_de_page_et_trie_par_date() {
        when(repository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of()));

        service.search(null, null, null, false, -3, 500);

        ArgumentCaptor<Pageable> pageable = ArgumentCaptor.forClass(Pageable.class);
        verify(repository).findAll(any(Specification.class), pageable.capture());
        assertThat(pageable.getValue().getPageNumber()).isZero();
        assertThat(pageable.getValue().getPageSize()).isEqualTo(EventService.MAX_PAGE_SIZE);
        assertThat(pageable.getValue().getSort().getOrderFor("startsAt")).isNotNull();
    }

    @Test
    void search_convertit_les_evenements_en_dto() {
        Event event = sampleEvent();
        when(repository.findAll(any(Specification.class), any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of(event)));

        PageResponse<EventDto> result = service.search("nova", EventCategory.CONCERT, "Paris", false, 0, 12);

        assertThat(result.content()).singleElement().satisfies(dto -> {
            assertThat(dto.title()).isEqualTo("Nova Echo");
            assertThat(dto.categoryLabel()).isEqualTo("Concert");
            assertThat(dto.venue().city()).isEqualTo("Paris");
        });
    }

    @Test
    void create_nettoie_les_champs_et_rattache_le_lieu() {
        Venue venue = sampleVenue();
        when(venueService.getEntity(7L)).thenReturn(venue);
        when(repository.save(any(Event.class))).thenAnswer(invocation -> invocation.getArgument(0));

        EventDto dto = service.create(new EventRequest("  Nova Echo  ", " ", null, EventCategory.CONCERT,
                LocalDateTime.of(2027, 2, 1, 20, 0), 7L, new BigDecimal("45.00"), ""));

        assertThat(dto.title()).isEqualTo("Nova Echo");
        assertThat(dto.artist()).isNull();
        assertThat(dto.imageUrl()).isNull();
        assertThat(dto.venue().name()).isEqualTo("Zénith Paris");
    }

    @Test
    void findById_leve_une_erreur_si_absent() {
        when(repository.findById(99L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.findById(99L))
                .isInstanceOf(NotFoundException.class)
                .hasMessageContaining("99");
    }

    private static Venue sampleVenue() {
        Venue venue = new Venue();
        venue.setName("Zénith Paris");
        venue.setCity("Paris");
        venue.setCapacity(6300);
        return venue;
    }

    private static Event sampleEvent() {
        Event event = new Event();
        event.setTitle("Nova Echo");
        event.setCategory(EventCategory.CONCERT);
        event.setStartsAt(LocalDateTime.of(2027, 2, 1, 20, 0));
        event.setVenue(sampleVenue());
        event.setPriceFrom(new BigDecimal("45.00"));
        return event;
    }
}
