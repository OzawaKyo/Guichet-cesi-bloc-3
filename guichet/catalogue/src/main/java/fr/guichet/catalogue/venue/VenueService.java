package fr.guichet.catalogue.venue;

import java.util.List;

import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import fr.guichet.catalogue.common.NotFoundException;

@Service
@Transactional(readOnly = true)
public class VenueService {

    private final VenueRepository repository;

    public VenueService(VenueRepository repository) {
        this.repository = repository;
    }

    public List<VenueDto> findAll() {
        return repository.findAll(Sort.by("city", "name")).stream().map(VenueDto::from).toList();
    }

    public List<String> findCities() {
        return repository.findDistinctCities();
    }

    public Venue getEntity(Long id) {
        return repository.findById(id).orElseThrow(() -> new NotFoundException("Lieu", id));
    }

    @Transactional
    public VenueDto create(VenueRequest request) {
        Venue venue = new Venue();
        apply(venue, request);
        return VenueDto.from(repository.save(venue));
    }

    @Transactional
    public VenueDto update(Long id, VenueRequest request) {
        Venue venue = getEntity(id);
        apply(venue, request);
        return VenueDto.from(venue);
    }

    private static void apply(Venue venue, VenueRequest request) {
        venue.setName(request.name().trim());
        venue.setCity(request.city().trim());
        venue.setAddress(request.address());
        venue.setCapacity(request.capacity());
    }
}
