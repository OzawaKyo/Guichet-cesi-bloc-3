package fr.guichet.notification.mail;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * @param from     expéditeur (« Nom &lt;adresse&gt; » accepté)
 * @param frontUrl adresse publique du front, pour les liens des mails
 */
@ConfigurationProperties("notification")
public record NotificationProperties(String from, String frontUrl) {

    public NotificationProperties {
        frontUrl = frontUrl == null ? "" : frontUrl.replaceAll("/+$", "");
    }
}
