package fr.guichet.reservation.common;

/** Règle métier non respectée : plus assez de places, événement passé, déjà annulée… */
public class BookingConflictException extends RuntimeException {

    private final Integer remaining;

    public BookingConflictException(String message) {
        this(message, null);
    }

    public BookingConflictException(String message, Integer remaining) {
        super(message);
        this.remaining = remaining;
    }

    public Integer getRemaining() {
        return remaining;
    }
}
