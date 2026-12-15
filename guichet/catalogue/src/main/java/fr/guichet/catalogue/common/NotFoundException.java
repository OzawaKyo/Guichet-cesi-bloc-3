package fr.guichet.catalogue.common;

public class NotFoundException extends RuntimeException {

    public NotFoundException(String resource, Long id) {
        super(resource + " introuvable : " + id);
    }
}
