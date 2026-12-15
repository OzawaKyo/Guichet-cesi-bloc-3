package fr.guichet.catalogue.event;

import java.time.LocalDateTime;

import org.springframework.data.jpa.domain.Specification;

/** Filtres combinables pour la recherche dans le catalogue. */
final class EventSpecifications {

    private EventSpecifications() {
    }

    static Specification<Event> matchesText(String text) {
        if (text == null || text.isBlank()) {
            return null;
        }
        String pattern = "%" + text.trim().toLowerCase() + "%";
        return (root, query, cb) -> cb.or(
                cb.like(cb.lower(root.get("title")), pattern),
                cb.like(cb.lower(root.get("artist")), pattern));
    }

    static Specification<Event> hasCategory(EventCategory category) {
        return category == null ? null : (root, query, cb) -> cb.equal(root.get("category"), category);
    }

    static Specification<Event> inCity(String city) {
        if (city == null || city.isBlank()) {
            return null;
        }
        return (root, query, cb) -> cb.equal(cb.lower(root.get("venue").get("city")), city.trim().toLowerCase());
    }

    static Specification<Event> startsAfter(LocalDateTime from) {
        return from == null ? null : (root, query, cb) -> cb.greaterThanOrEqualTo(root.get("startsAt"), from);
    }
}
