package fr.guichet.catalogue.event;

/** Catégories d'événements proposées par la billetterie. */
public enum EventCategory {
    CONCERT("Concert"),
    FESTIVAL("Festival"),
    THEATRE("Théâtre"),
    HUMOUR("Humour"),
    SPORT("Sport"),
    CONFERENCE("Conférence");

    private final String label;

    EventCategory(String label) {
        this.label = label;
    }

    public String getLabel() {
        return label;
    }
}
