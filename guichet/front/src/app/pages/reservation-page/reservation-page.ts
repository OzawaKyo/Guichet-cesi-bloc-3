import { CurrencyPipe, DatePipe } from '@angular/common';
import { Component, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { ReservationApi, reservationErrorMessage } from '../../core/reservation-api';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe],
  selector: 'g-reservation-page',
  styleUrl: './reservation-page.scss',
  templateUrl: './reservation-page.html',
})
export class ReservationPage {
  private readonly api = inject(ReservationApi);

  /** Paramètre de route « :reference ». */
  readonly reference = input.required<string>();
  /** Query param « ?nouvelle=1 » ajouté juste après la réservation. */
  readonly nouvelle = input<string>();

  protected readonly reservation = this.api.byReference(computed(() => this.reference()));
  protected readonly justBooked = computed(() => this.nouvelle() === '1');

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
