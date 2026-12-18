package fr.guichet.notification.mail;

import static org.springframework.web.util.HtmlUtils.htmlEscape;

import java.math.BigDecimal;
import java.text.NumberFormat;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.Optional;

import org.springframework.stereotype.Component;
import org.springframework.web.util.UriUtils;

import fr.guichet.notification.events.ReservationEvent;

/**
 * Contenu des mails (texte + HTML). Le HTML n'utilise que des tableaux et des styles
 * en ligne : c'est ce que les clients mail (Gmail, Outlook…) affichent correctement.
 * Toutes les valeurs venant de l'événement sont échappées.
 */
@Component
public class MailTemplates {

    private static final Locale FR = Locale.FRENCH;
    private static final DateTimeFormatter DATE_TIME = DateTimeFormatter.ofPattern("EEEE d MMMM yyyy 'à' HH'h'mm", FR);
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH'h'mm", FR);
    private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("EEEE d MMMM", FR);

    static final String CANCELLED_BY_CUSTOMER = "Annulée par le client";

    // Charte du front : noir profond, billet couleur papier, texte encre.
    private static final String BG = "#070707";
    private static final String TEXT = "#f4f3f0";
    private static final String MUTED = "#a8a6a1";
    private static final String PAPER = "#f3f1ec";
    private static final String INK = "#0a0a0a";
    private static final String INK_MUTED = "#55534e";
    private static final String FONT = "'Inter','Segoe UI',Roboto,'Helvetica Neue',Arial,sans-serif";
    private static final String MONO = "'JetBrains Mono','SFMono-Regular',Menlo,Consolas,monospace";

    private final NotificationProperties properties;

    public MailTemplates(NotificationProperties properties) {
        this.properties = properties;
    }

    /** Mail correspondant à l'événement, ou vide si ce type ne donne pas lieu à un mail. */
    public Optional<Email> render(ReservationEvent event) {
        return Optional.ofNullable(switch (event.type()) {
            case ReservationEvent.CREATED -> pending(event);
            case ReservationEvent.CONFIRMED -> confirmed(event);
            case ReservationEvent.CANCELLED -> cancelled(event);
            default -> null;
        });
    }

    // ------------------------------------------------------------------ contenus

    private Email pending(ReservationEvent e) {
        String deadline = e.paymentDeadline() == null ? null : TIME.format(e.paymentDeadline());
        String subject = deadline == null
                ? "Vos places sont bloquées · " + e.reference()
                : "Vos places sont bloquées : payez avant " + deadline + " · " + e.reference();
        String intro = "Nous gardons " + seats(e) + " pour « " + e.eventTitle() + " ». "
                + (deadline == null
                        ? "Finalisez le paiement pour confirmer votre réservation."
                        : "Finalisez le paiement avant " + deadline + " (" + DAY.format(e.paymentDeadline())
                                + "), sinon elles seront remises en vente.");
        return build(e, new Content(subject, "Étape 2 sur 2", "Vos places sont bloquées", intro,
                "EN ATTENTE DE PAIEMENT", "Payer maintenant", reservationUrl(e),
                deadline == null ? null : "À payer avant " + deadline));
    }

    private Email confirmed(ReservationEvent e) {
        String intro = "Votre réservation pour « " + e.eventTitle() + " » est confirmée. "
                + "Présentez la référence " + e.reference() + " à l'entrée.";
        return build(e, new Content("Vos billets sont confirmés · " + e.eventTitle(), "C'est réglé",
                "Vos billets sont confirmés", intro, "CONFIRMÉE", "Voir mon billet", reservationUrl(e), null));
    }

    private Email cancelled(ReservationEvent e) {
        String reason = e.reason() == null ? "Réservation annulée" : e.reason();
        if (CANCELLED_BY_CUSTOMER.equals(reason)) {
            String intro = "Votre réservation pour « " + e.eventTitle() + " » a bien été annulée "
                    + "et les places ont été remises en vente."
                    + (paid(e) ? " Si un paiement a été effectué, il vous sera remboursé automatiquement "
                            + "sur le moyen de paiement utilisé (comptez quelques jours ouvrés)." : "");
            return build(e, new Content("Réservation annulée · " + e.reference(), "Annulation",
                    "Réservation annulée", intro, "ANNULÉE", "Voir les événements", properties.frontUrl() + "/",
                    null));
        }
        String intro = "Le paiement de votre réservation pour « " + e.eventTitle()
                + " » n'a pas été finalisé à temps (" + lowerFirst(reason) + "). "
                + "Les places ont été remises en vente : vous pouvez réserver à nouveau tant qu'il en reste.";
        return build(e, new Content("Réservation expirée · " + e.reference(), "Délai dépassé",
                "Réservation expirée", intro, "EXPIRÉE", "Réserver à nouveau", properties.frontUrl() + "/", null));
    }

    // ------------------------------------------------------------------ mise en forme

    private record Content(String subject, String eyebrow, String title, String intro, String status,
            String cta, String ctaUrl, String highlight) {
    }

    private Email build(ReservationEvent e, Content c) {
        return new Email(c.subject(), text(e, c), html(e, c));
    }

    private String text(ReservationEvent e, Content c) {
        StringBuilder sb = new StringBuilder();
        sb.append(greeting(e)).append("\n\n").append(c.intro()).append("\n\n");
        sb.append("Référence : ").append(e.reference()).append('\n');
        sb.append("Événement : ").append(e.eventTitle()).append('\n');
        if (e.eventStartsAt() != null) {
            sb.append("Date      : ").append(capitalize(DATE_TIME.format(e.eventStartsAt()))).append('\n');
        }
        if (venue(e) != null) {
            sb.append("Lieu      : ").append(venue(e)).append('\n');
        }
        sb.append("Billets   : ").append(quantity(e)).append('\n');
        sb.append("Total     : ").append(amount(e.totalAmount())).append("\n\n");
        sb.append(c.cta()).append(" : ").append(c.ctaUrl()).append("\n\n");
        sb.append("— Guichet, la billetterie\n");
        sb.append("Mail automatique, merci de ne pas y répondre.\n");
        return sb.toString();
    }

    private String html(ReservationEvent e, Content c) {
        String date = e.eventStartsAt() == null ? null : capitalize(DATE_TIME.format(e.eventStartsAt()));
        StringBuilder rows = new StringBuilder();
        rows.append(cell("Référence", "<span style=\"font-family:" + MONO + ";letter-spacing:1px;\">"
                + h(e.reference()) + "</span>"));
        rows.append(cell("Billets", h(quantity(e))));
        rows.append(cell("Total", "<strong style=\"font-size:18px;\">" + h(amount(e.totalAmount())) + "</strong>"));

        String highlight = c.highlight() == null ? "" : """
                <tr><td style="padding:0 0 24px 0;">
                  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0"><tr>
                    <td style="border:1px solid #3a3936;border-radius:12px;padding:14px 18px;font-family:%s;font-size:15px;color:%s;">
                      &#9203;&nbsp; <strong>%s</strong>
                    </td>
                  </tr></table>
                </td></tr>
                """.formatted(FONT, TEXT, h(c.highlight()));

        return """
                <!DOCTYPE html>
                <html lang="fr">
                <head>
                <meta charset="utf-8">
                <meta name="viewport" content="width=device-width,initial-scale=1">
                <meta name="color-scheme" content="dark">
                <meta name="supported-color-schemes" content="dark">
                <title>%1$s</title>
                </head>
                <body style="margin:0;padding:0;background:%2$s;">
                <div style="display:none;max-height:0;overflow:hidden;opacity:0;">%3$s</div>
                <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0" bgcolor="%2$s" style="background:%2$s;">
                <tr><td align="center" style="padding:32px 16px;">
                  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;">
                    <tr><td style="padding:0 0 28px 0;font-family:%4$s;font-size:13px;font-weight:700;letter-spacing:6px;color:%5$s;">GUICHET</td></tr>
                    <tr><td style="padding:0 0 8px 0;font-family:%4$s;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:%6$s;">%7$s</td></tr>
                    <tr><td style="padding:0 0 14px 0;font-family:%8$s;font-size:30px;line-height:1.15;font-weight:800;color:%5$s;">%9$s</td></tr>
                    <tr><td style="padding:0 0 6px 0;font-family:%8$s;font-size:16px;line-height:1.6;color:%5$s;">%10$s</td></tr>
                    <tr><td style="padding:0 0 26px 0;font-family:%8$s;font-size:16px;line-height:1.6;color:%6$s;">%3$s</td></tr>
                    %11$s
                    <tr><td style="padding:0 0 28px 0;">
                      <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0" bgcolor="%12$s" style="background:%12$s;border-radius:16px;">
                        <tr><td style="padding:22px 24px 0 24px;">
                          <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0"><tr>
                            <td style="font-family:%4$s;font-size:11px;letter-spacing:2px;color:%13$s;">GUICHET · E-BILLET</td>
                            <td align="right" style="font-family:%4$s;font-size:11px;font-weight:700;letter-spacing:1px;color:%14$s;">%15$s</td>
                          </tr></table>
                        </td></tr>
                        <tr><td style="padding:14px 24px 4px 24px;font-family:%8$s;font-size:24px;line-height:1.2;font-weight:800;color:%14$s;">%16$s</td></tr>
                        %17$s
                        <tr><td style="padding:18px 24px 0 24px;"><div style="border-top:2px dashed #cfccc4;font-size:0;line-height:0;">&nbsp;</div></td></tr>
                        <tr><td style="padding:16px 24px 22px 24px;">
                          <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0"><tr>%18$s</tr></table>
                        </td></tr>
                      </table>
                    </td></tr>
                    <tr><td style="padding:0 0 36px 0;">
                      <a href="%19$s" style="display:inline-block;background:#ffffff;color:%14$s;font-family:%8$s;font-size:16px;font-weight:700;text-decoration:none;padding:14px 28px;border-radius:999px;">%20$s &rarr;</a>
                    </td></tr>
                    <tr><td style="border-top:1px solid #262624;padding:18px 0 0 0;font-family:%8$s;font-size:12px;line-height:1.6;color:%6$s;">
                      Guichet, la billetterie. Mail automatique, merci de ne pas y répondre.<br>
                      Si le bouton ne fonctionne pas, copiez ce lien : <a href="%19$s" style="color:%6$s;">%21$s</a>
                    </td></tr>
                  </table>
                </td></tr>
                </table>
                </body>
                </html>
                """.formatted(
                h(c.subject()), BG, h(c.intro()), MONO, TEXT, MUTED, h(c.eyebrow()), FONT, h(c.title()),
                h(greeting(e)), highlight, PAPER, INK_MUTED, INK, h(c.status()), h(e.eventTitle()),
                details(date, venue(e)), rows, h(c.ctaUrl()), h(c.cta()), h(c.ctaUrl()));
    }

    private static String details(String date, String venue) {
        StringBuilder sb = new StringBuilder();
        if (date != null) {
            sb.append(detailLine("&#128197;", h(date)));
        }
        if (venue != null) {
            sb.append(detailLine("&#128205;", h(venue)));
        }
        return sb.toString();
    }

    private static String detailLine(String icon, String value) {
        return "<tr><td style=\"padding:6px 24px 0 24px;font-family:" + FONT + ";font-size:15px;color:" + INK
                + ";\">" + icon + "&nbsp; " + value + "</td></tr>";
    }

    private static String cell(String label, String valueHtml) {
        return "<td valign=\"top\" style=\"padding:0 12px 0 0;\">"
                + "<div style=\"font-family:" + MONO + ";font-size:10px;letter-spacing:2px;text-transform:uppercase;color:"
                + INK_MUTED + ";\">" + h(label) + "</div>"
                + "<div style=\"padding-top:4px;font-family:" + FONT + ";font-size:15px;color:" + INK + ";\">"
                + valueHtml + "</div></td>";
    }

    // ------------------------------------------------------------------ outils

    private String reservationUrl(ReservationEvent e) {
        return properties.frontUrl() + "/reservations/" + UriUtils.encodePathSegment(e.reference(), "UTF-8");
    }

    private static String greeting(ReservationEvent e) {
        String name = e.customerName() == null ? "" : e.customerName().trim();
        return name.isEmpty() ? "Bonjour," : "Bonjour " + name + ",";
    }

    private static String seats(ReservationEvent e) {
        int n = e.quantity() == null ? 1 : e.quantity();
        return n + (n > 1 ? " places" : " place");
    }

    private static String quantity(ReservationEvent e) {
        int n = e.quantity() == null ? 1 : e.quantity();
        return n + (n > 1 ? " billets" : " billet");
    }

    private static String venue(ReservationEvent e) {
        if (e.venueName() == null) {
            return null;
        }
        return e.venueCity() == null ? e.venueName() : e.venueName() + ", " + e.venueCity();
    }

    private static boolean paid(ReservationEvent e) {
        return e.totalAmount() != null && e.totalAmount().signum() > 0;
    }

    static String amount(BigDecimal value) {
        if (value == null || value.signum() == 0) {
            return "Gratuit";
        }
        return NumberFormat.getCurrencyInstance(Locale.FRANCE).format(value);
    }

    private static String capitalize(String value) {
        return value.isEmpty() ? value : Character.toUpperCase(value.charAt(0)) + value.substring(1);
    }

    private static String lowerFirst(String value) {
        return value.isEmpty() ? value : Character.toLowerCase(value.charAt(0)) + value.substring(1);
    }

    private static String h(String value) {
        return value == null ? "" : htmlEscape(value, "UTF-8");
    }

    /** Utilisé par les tests : date au format des mails. */
    static String formatDate(LocalDateTime value) {
        return capitalize(DATE_TIME.format(value));
    }
}
