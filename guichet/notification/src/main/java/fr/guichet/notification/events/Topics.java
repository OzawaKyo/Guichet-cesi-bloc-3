package fr.guichet.notification.events;

/** Topics Kafka lus par le service notification (créés par les services qui les publient). */
public final class Topics {

    /** Publié par le service réservation. */
    public static final String RESERVATIONS = "guichet.reservations";

    private Topics() {
    }
}
