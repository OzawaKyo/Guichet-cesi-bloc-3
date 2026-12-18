import { Component, DestroyRef, OnInit, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { PaymentApi, paymentErrorMessage } from '../../core/payment-api';
import { ReservationApi } from '../../core/reservation-api';
import { ReservationStatus } from '../../core/reservation.models';
import { Icon } from '../../shared/icon/icon';

type Step = 'checking' | 'confirmed' | 'processing' | 'failed' | 'error';

/**
 * Page de retour après Stripe Checkout. Le service paiement vérifie la session
 * chez Stripe et publie l'événement Kafka ; on attend ensuite que le service
 * réservation ait confirmé (traitement asynchrone, quelques secondes au plus).
 */
@Component({
  imports: [RouterLink, Icon],
  selector: 'g-payment-return-page',
  styleUrl: './payment-return-page.scss',
  templateUrl: './payment-return-page.html',
})
export class PaymentReturnPage implements OnInit {
  private readonly payments = inject(PaymentApi);
  private readonly reservations = inject(ReservationApi);
  private readonly destroyRef = inject(DestroyRef);

  /** Query param « ?ref= » ajouté par le service paiement dans l'URL de retour. */
  readonly ref = input<string>();

  protected readonly step = signal<Step>('checking');

  /** Confettis de la confirmation : positions fixes, calculées une fois. */
  protected readonly confetti = Array.from({ length: 36 }, (_, id) => ({
    id,
    x: (id * 37) % 100,
    delay: (id * 53) % 600,
    rotate: ((id * 97) % 720) - 360,
    size: 5 + ((id * 7) % 6),
  }));
  protected readonly message = signal<string | null>(null);
  private destroyed = false;

  constructor() {
    this.destroyRef.onDestroy(() => (this.destroyed = true));
  }

  async ngOnInit(): Promise<void> {
    const reference = this.ref();
    if (!reference) {
      this.step.set('error');
      this.message.set('Référence de réservation manquante.');
      return;
    }
    try {
      const payment = await firstValueFrom(this.payments.confirm(reference));
      if (payment.status === 'FAILED' || payment.status === 'CANCELLED') {
        this.step.set('failed');
        return;
      }
      if (payment.status !== 'PAID') {
        this.step.set('processing');
        return;
      }
      this.step.set((await this.waitForConfirmation(reference)) ? 'confirmed' : 'processing');
    } catch (error) {
      this.step.set('error');
      this.message.set(paymentErrorMessage(error));
    }
  }

  /** Interroge la réservation jusqu'à ce qu'elle passe CONFIRMED (≈ 10 s max). */
  private async waitForConfirmation(reference: string): Promise<boolean> {
    for (let attempt = 0; attempt < 10 && !this.destroyed; attempt++) {
      const status = await this.reservationStatus(reference);
      if (status === 'CONFIRMED') return true;
      await new Promise((resolve) => setTimeout(resolve, 1000));
    }
    return false;
  }

  private async reservationStatus(reference: string): Promise<ReservationStatus | null> {
    try {
      const reservation = await firstValueFrom(this.reservations.fetch(reference));
      return reservation.status;
    } catch {
      return null;
    }
  }
}
