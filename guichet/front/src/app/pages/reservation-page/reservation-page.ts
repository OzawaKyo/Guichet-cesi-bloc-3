import { CurrencyPipe, DatePipe } from '@angular/common';
import { DOCUMENT, Component, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { PaymentApi, paymentErrorMessage } from '../../core/payment-api';
import { ReservationApi, reservationErrorMessage } from '../../core/reservation-api';
import { Reservation, STATUS_LABELS } from '../../core/reservation.models';
import { formatCountdown, injectNow, toTime } from '../../core/time';
import { Barcode } from '../../shared/barcode/barcode';
import { Icon } from '../../shared/icon/icon';

/** Rayon du cercle de compte à rebours (SVG 120 × 120). */
const RING_RADIUS = 52;

/** Fichier iCalendar (.ics) de l'événement, pour l'ajouter à un agenda. */
function toIcs(r: Reservation): string {
  // Heures en UTC (suffixe « Z ») : l'agenda les convertit dans le fuseau de l'utilisateur.
  const utc = (ms: number) => new Date(ms).toISOString().replace(/[-:]/g, '').slice(0, 15) + 'Z';
  const start = toTime(r.eventStartsAt);
  const escape = (text: string) => text.replace(/[,;\\]/g, (c) => `\\${c}`);
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Guichet//Billetterie//FR',
    'BEGIN:VEVENT',
    `UID:${r.reference}@guichet`,
    `DTSTART:${utc(start)}`,
    `DTEND:${utc(start + 3 * 3_600_000)}`,
    `SUMMARY:${escape(r.eventTitle)}`,
    `LOCATION:${escape(`${r.venueName}, ${r.venueCity}`)}`,
    `DESCRIPTION:${escape(`Réservation ${r.reference} · ${r.quantity} billet(s)`)}`,
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\r\n');
}

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe, Barcode, Icon],
  selector: 'g-reservation-page',
  styleUrl: './reservation-page.scss',
  templateUrl: './reservation-page.html',
})
export class ReservationPage {
  private readonly api = inject(ReservationApi);
  private readonly payments = inject(PaymentApi);
  private readonly document = inject(DOCUMENT);
  private readonly now = injectNow(1000);

  /** Paramètre de route « :reference ». */
  readonly reference = input.required<string>();
  /** Query param « ?nouvelle=1 » ajouté juste après la réservation. */
  readonly nouvelle = input<string>();
  /** Query param « ?paiement=annule » : retour depuis Stripe sans payer. */
  readonly paiement = input<string>();

  protected readonly reservation = this.api.byReference(computed(() => this.reference()));
  protected readonly justBooked = computed(() => this.nouvelle() === '1');
  protected readonly paymentAbandoned = computed(() => this.paiement() === 'annule');
  protected readonly labels = STATUS_LABELS;

  protected readonly inactive = computed(() => {
    const status = this.reservation.value()?.status;
    return status === 'CANCELLED' || status === 'EXPIRED';
  });

  /* --- Compte à rebours du paiement ----------------------------------------- */

  protected readonly ringRadius = RING_RADIUS;
  protected readonly ringLength = 2 * Math.PI * RING_RADIUS;

  private readonly deadline = computed(() => {
    const r = this.reservation.value();
    return r?.status === 'PENDING_PAYMENT' && r.paymentDeadline ? toTime(r.paymentDeadline) : undefined;
  });
  protected readonly remainingMs = computed(() => {
    const deadline = this.deadline();
    return deadline === undefined ? 0 : Math.max(0, deadline - this.now());
  });
  protected readonly countdown = computed(() => formatCountdown(this.remainingMs()));
  protected readonly expiredLocally = computed(() => this.deadline() !== undefined && this.remainingMs() === 0);
  /** Part du délai écoulée (0 → 1), pour le cercle. */
  protected readonly elapsed = computed(() => {
    const r = this.reservation.value();
    const deadline = this.deadline();
    if (!r || deadline === undefined) return 0;
    const total = deadline - toTime(r.createdAt);
    return total > 0 ? 1 - this.remainingMs() / total : 1;
  });
  protected readonly urgent = computed(() => this.deadline() !== undefined && this.remainingMs() < 5 * 60_000);

  /* --- Paiement -------------------------------------------------------------- */

  protected readonly redirecting = signal(false);
  protected readonly payError = signal<string | null>(null);

  /** Redirige vers la page de paiement Stripe. */
  protected pay(reference: string): void {
    this.redirecting.set(true);
    this.payError.set(null);
    this.payments.checkoutUrl(reference).subscribe({
      next: (url) => this.document.location.assign(url),
      error: (error) => {
        this.redirecting.set(false);
        this.payError.set(paymentErrorMessage(error));
      },
    });
  }

  /* --- Outils du billet ------------------------------------------------------- */

  protected readonly icsHref = computed(() => {
    const r = this.reservation.value();
    return r ? `data:text/calendar;charset=utf-8,${encodeURIComponent(toIcs(r))}` : '';
  });

  protected readonly copied = signal(false);

  protected async copyReference(reference: string): Promise<void> {
    try {
      await this.document.defaultView?.navigator.clipboard.writeText(reference);
      this.copied.set(true);
      setTimeout(() => this.copied.set(false), 2000);
    } catch {
      this.copied.set(false);
    }
  }

  /* --- Annulation --------------------------------------------------------------- */

  protected readonly confirmingCancel = signal(false);
  protected readonly cancelling = signal(false);
  protected readonly cancelError = signal<string | null>(null);

  protected async cancel(reference: string): Promise<void> {
    this.cancelling.set(true);
    this.cancelError.set(null);
    try {
      const updated = await firstValueFrom(this.api.cancel(reference));
      this.reservation.set(updated);
      this.confirmingCancel.set(false);
    } catch (error) {
      this.cancelError.set(reservationErrorMessage(error));
    } finally {
      this.cancelling.set(false);
    }
  }
}
