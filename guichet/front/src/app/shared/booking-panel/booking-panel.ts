import { CurrencyPipe, DecimalPipe } from '@angular/common';
import { Component, computed, inject, input, signal } from '@angular/core';
import { FormField, email, form, max, maxLength, min, required, submit } from '@angular/forms/signals';
import { Router } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { MAX_TICKETS, ReservationApi, reservationErrorMessage } from '../../core/reservation-api';

interface BookingModel {
  customerName: string;
  customerEmail: string;
  quantity: number;
}

/** Formulaire de réservation affiché sur la fiche d'un événement. */
@Component({
  imports: [FormField, CurrencyPipe, DecimalPipe],
  selector: 'g-booking-panel',
  styleUrl: './booking-panel.scss',
  templateUrl: './booking-panel.html',
})
export class BookingPanel {
  private readonly api = inject(ReservationApi);
  private readonly router = inject(Router);

  readonly eventId = input.required<number>();
  readonly unitPrice = input.required<number>();
  /** Événement déjà passé : réservation fermée. */
  readonly past = input(false);

  protected readonly availability = this.api.availability(computed(() => this.eventId()));
  protected readonly remaining = computed(() => this.availability.value()?.remaining);
  protected readonly maxQuantity = computed(() => Math.min(MAX_TICKETS, this.remaining() ?? MAX_TICKETS));

  private readonly model = signal<BookingModel>({ customerName: '', customerEmail: '', quantity: 1 });

  protected readonly bookingForm = form(this.model, (f) => {
    required(f.customerName, { message: 'Votre nom est obligatoire.' });
    maxLength(f.customerName, 120, { message: '120 caractères maximum.' });
    required(f.customerEmail, { message: 'Votre e-mail est obligatoire.' });
    email(f.customerEmail, { message: 'Adresse e-mail invalide.' });
    min(f.quantity, 1, { message: 'Au moins 1 billet.' });
    max(f.quantity, () => this.maxQuantity(), { message: 'Trop de billets demandés.' });
  });

  protected readonly total = computed(() => this.unitPrice() * (this.model().quantity || 0));
  protected readonly serverError = signal<string | null>(null);

  protected async book(event: SubmitEvent): Promise<void> {
    event.preventDefault();
    this.serverError.set(null);

    await submit(this.bookingForm, async () => {
      try {
        const reservation = await firstValueFrom(this.api.book({ eventId: this.eventId(), ...this.model() }));
        await this.router.navigate(['/reservations', reservation.reference], { queryParams: { nouvelle: 1 } });
      } catch (error) {
        this.serverError.set(reservationErrorMessage(error));
        this.availability.reload();
      }
      return undefined;
    });
  }
}
