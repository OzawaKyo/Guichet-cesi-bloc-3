package fr.guichet.notification.mail;

/** Mail prêt à partir : sujet, version texte et version HTML. */
public record Email(String subject, String text, String html) {
}
