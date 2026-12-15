import { CurrencyPipe, DatePipe } from '@angular/common';
import { DOCUMENT, Component, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { PaymentApi, paymentErrorMessage } from '../../core/payment-api';
import { ReservationApi, reservationErrorMessage } from '../../core/reservation-api';
import { STATUS_LABELS } from '../../core/reservation.models';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe],
  selector: 'g-reservation-page',
  styleUrl: './reservation-page.scss',
  templateUrl: './reservation-page.html',
})
export class ReservationPage {
  private readonly api = inject(ReservationApi);
  private readonly payments = inject(PaymentApi);
  private readonly document = inject(DOCUMENT);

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
