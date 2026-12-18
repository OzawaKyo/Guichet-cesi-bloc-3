package fr.guichet.notification.mail;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import org.junit.jupiter.api.Test;

import fr.guichet.notification.events.ReservationEvent;

class MailTemplatesTest {

    private static final LocalDateTime STARTS = LocalDateTime.of(2027, 3, 12, 20, 30);
    private final MailTemplates templates = new MailTemplates(
            new NotificationProperties("Guichet <billetterie@guichet.local>", "http://front.test/"));

    private static ReservationEvent event(String type, String title, BigDecimal total, LocalDateTime deadline,
            String reason) {
        return new ReservationEvent(type, "G-ABCDEFGH", title, "alice@example.com", 2, total, deadline, reason,
                LocalDateTime.of(2027, 1, 1, 12, 0), "Alice Martin", STARTS, "Zénith", "Paris");
    }

    @Test
    void pendingMailGivesDeadlineAndPaymentLink() {
        Email mail = templates.render(event(ReservationEvent.CREATED, "Nova Echo", new BigDecimal("79.00"),
                LocalDateTime.of(2027, 1, 1, 12, 30), null)).orElseThrow();

        assertThat(mail.subject()).isEqualTo("Vos places sont bloquées : payez avant 12h30 · G-ABCDEFGH");
        assertThat(mail.text())
                .contains("Bonjour Alice Martin,")
                .contains("Nous gardons 2 places")
                .contains("Vendredi 12 mars 2027 à 20h30")
                .contains("Zénith, Paris")
                .contains("79,00")
                .contains("http://front.test/reservations/G-ABCDEFGH");
        assertThat(mail.html())
                .contains("À payer avant 12h30")
                .contains("href=\"http://front.test/reservations/G-ABCDEFGH\"")
                .contains("EN ATTENTE DE PAIEMENT");
    }

    @Test
    void confirmedMailIsSentForFreeReservationsToo() {
        Email mail = templates.render(event(ReservationEvent.CONFIRMED, "Expo", BigDecimal.ZERO, null, null))
                .orElseThrow();

        assertThat(mail.subject()).isEqualTo("Vos billets sont confirmés · Expo");
        assertThat(mail.text()).contains("Total     : Gratuit").contains("Présentez la référence G-ABCDEFGH");
        assertThat(mail.html()).contains("CONFIRMÉE");
    }

    @Test
    void customerCancellationMentionsRefundOnlyWhenPaying() {
        Email paid = templates.render(event(ReservationEvent.CANCELLED, "Nova Echo", new BigDecimal("79.00"), null,
                MailTemplates.CANCELLED_BY_CUSTOMER)).orElseThrow();
        Email free = templates.render(event(ReservationEvent.CANCELLED, "Expo", BigDecimal.ZERO, null,
                MailTemplates.CANCELLED_BY_CUSTOMER)).orElseThrow();

        assertThat(paid.subject()).isEqualTo("Réservation annulée · G-ABCDEFGH");
        assertThat(paid.text()).contains("remboursé automatiquement");
        assertThat(free.text()).doesNotContain("remboursé");
    }

    @Test
    void expiryMailExplainsTheReason() {
        Email mail = templates.render(event(ReservationEvent.CANCELLED, "Nova Echo", new BigDecimal("79.00"), null,
                "Délai de paiement dépassé")).orElseThrow();

        assertThat(mail.subject()).isEqualTo("Réservation expirée · G-ABCDEFGH");
        assertThat(mail.text()).contains("(délai de paiement dépassé)").doesNotContain("remboursé");
    }

    @Test
    void valuesAreHtmlEscaped() {
        Email mail = templates.render(event(ReservationEvent.CONFIRMED, "<script>alert(1)</script> & Co",
                BigDecimal.TEN, null, null)).orElseThrow();

        assertThat(mail.html()).doesNotContain("<script>").contains("&lt;script&gt;").contains("&amp; Co");
    }

    @Test
    void oldEventsWithoutDetailsStillRender() {
        ReservationEvent old = new ReservationEvent(ReservationEvent.CREATED, "G-OLD00001", "Nova Echo",
                "alice@example.com", 1, new BigDecimal("39.50"), null, null, null, null, null, null, null);

        Email mail = templates.render(old).orElseThrow();

        assertThat(mail.text()).startsWith("Bonjour,").contains("1 billet").doesNotContain("Date");
    }

    @Test
    void unknownTypeHasNoMail() {
        assertThat(templates.render(event("RESERVATION_ARCHIVED", "X", BigDecimal.ONE, null, null))).isEmpty();
    }
}
