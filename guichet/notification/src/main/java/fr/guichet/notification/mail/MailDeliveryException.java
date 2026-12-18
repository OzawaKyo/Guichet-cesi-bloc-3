package fr.guichet.notification.mail;

/** Le serveur SMTP a refusé ou n'a pas pu recevoir le mail : le message Kafka sera rejoué. */
public class MailDeliveryException extends RuntimeException {

    public MailDeliveryException(String message, Throwable cause) {
        super(message, cause);
    }
}
