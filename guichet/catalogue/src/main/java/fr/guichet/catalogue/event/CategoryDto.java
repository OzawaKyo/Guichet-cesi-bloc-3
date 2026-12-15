package fr.guichet.catalogue.event;

public record CategoryDto(EventCategory code, String label) {

    public static CategoryDto from(EventCategory category) {
        return new CategoryDto(category, category.getLabel());
    }
}
