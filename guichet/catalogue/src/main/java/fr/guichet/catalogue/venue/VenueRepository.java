package fr.guichet.catalogue.venue;

import java.util.List;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface VenueRepository extends JpaRepository<Venue, Long> {

    @Query("select distinct v.city from Venue v order by v.city")
    List<String> findDistinctCities();
}
