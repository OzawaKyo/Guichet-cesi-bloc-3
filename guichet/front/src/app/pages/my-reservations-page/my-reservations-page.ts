import { CurrencyPipe, DatePipe } from '@angular/common';
import { Component, inject, signal } from '@angular/core';
import { FormField, email, form, required, submit } from '@angular/forms/signals';
import { RouterLink } from '@angular/router';

import { ReservationApi } from '../../core/reservation-api';
import { STATUS_LABELS } from '../../core/reservation.models';

@Component({
  imports: [FormField, RouterLink, DatePipe, CurrencyPipe],
  selector: 'g-my-reservations-page',
  styleUrl: './my-reservations-page.scss',
  templateUrl: './my-reservations-page.html',
})
export class MyReservationsPage {
  private readonly api = inject(ReservationApi);

  private readonly model = signal({ email: '' });
  protected readonly searchForm = form(this.model, (f) => {
    required(f.email, { message: 'Saisissez votre e-mail.' });
    email(f.email, { message: 'Adresse e-mail invalide.' });
  });

  /** E-mail validé : déclenche la recherche. */
  private readonly searchedEmail = signal<string | undefined>(undefined);
  protected readonly reservations = this.api.byEmail(this.searchedEmail);
  protected readonly labels = STATUS_LABELS;

  protected async search(event: SubmitEvent): Promise<void> {
    event.preventDefault();
    await submit(this.searchForm, async () => {
      this.searchedEmail.set(this.model().email.trim().toLowerCase());
      return undefined;
    });
  }
}
