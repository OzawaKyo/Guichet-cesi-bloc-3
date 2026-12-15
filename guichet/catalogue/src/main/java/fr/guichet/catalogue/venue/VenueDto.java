package fr.guichet.catalogue.venue;

public record VenueDto(Long id, String name, String city, String address, Integer capacity) {

    public static VenueDto from(Venue venue) {
        return new VenueDto(venue.getId(), venue.getName(), venue.getCity(),
                venue.getAddress(), venue.getCapacity());
    }
}
