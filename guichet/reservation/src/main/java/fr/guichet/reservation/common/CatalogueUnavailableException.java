package fr.guichet.reservation.common;

public class CatalogueUnavailableException extends RuntimeException {

    public CatalogueUnavailableException(Throwable cause) {
        super("Le service catalogue ne répond pas", cause);
    }
}
