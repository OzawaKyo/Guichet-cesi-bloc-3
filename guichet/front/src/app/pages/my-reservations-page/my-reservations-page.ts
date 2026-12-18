import { CurrencyPipe, DatePipe } from '@angular/common';
import { Component, computed, inject, signal } from '@angular/core';
import { FormField, email, form, required, submit } from '@angular/forms/signals';
import { RouterLink } from '@angular/router';

import { ReservationApi } from '../../core/reservation-api';
import { Reservation, ReservationStatus, STATUS_LABELS } from '../../core/reservation.models';
import { injectNow, relativeDay, toTime } from '../../core/time';
import { Icon } from '../../shared/icon/icon';

type Filter = 'ALL' | ReservationStatus;

interface Group {
  key: string;
  title: string;
  items: Reservation[];
}

@Component({
  imports: [FormField, RouterLink, DatePipe, CurrencyPipe, Icon],
  selector: 'g-my-reservations-page',
  styleUrl: './my-reservations-page.scss',
  templateUrl: './my-reservations-page.html',
})
export class MyReservationsPage {
  private readonly api = inject(ReservationApi);
  private readonly now = injectNow(60_000);

  private readonly model = signal({ email: '' });
  protected readonly searchForm = form(this.model, (f) => {
    required(f.email, { message: 'Saisissez votre e-mail.' });
    email(f.email, { message: 'Adresse e-mail invalide.' });
  });

  /** E-mail validé : déclenche la recherche. */
  protected readonly searchedEmail = signal<string | undefined>(undefined);
  protected readonly reservations = this.api.byEmail(this.searchedEmail);
  protected readonly labels = STATUS_LABELS;

  protected readonly filter = signal<Filter>('ALL');

  private readonly list = computed(() =>
    this.reservations.hasValue() ? this.reservations.value() : [],
  );

  /** Onglets de filtre, avec le nombre de réservations de chaque statut. */
  protected readonly filters = computed(() => {
    const list = this.list();
    const count = (status: ReservationStatus) => list.filter((r) => r.status === status).length;
    return [
      { key: 'ALL' as Filter, label: 'Toutes', count: list.length },
      { key: 'PENDING_PAYMENT' as Filter, label: 'À payer', count: count('PENDING_PAYMENT') },
      { key: 'CONFIRMED' as Filter, label: 'Confirmées', count: count('CONFIRMED') },
      { key: 'CANCELLED' as Filter, label: 'Annulées', count: count('CANCELLED') + count('EXPIRED') },
    ].filter((f) => f.key === 'ALL' || f.count > 0);
  });

  /** « À venir » (billets actifs, triés par date) puis « Archives ». */
  protected readonly groups = computed<Group[]>(() => {
    const filter = this.filter();
    const now = this.now();
    const visible = this.list().filter(
      (r) =>
        filter === 'ALL' ||
        r.status === filter ||
        (filter === 'CANCELLED' && r.status === 'EXPIRED'),
    );
    const isActive = (r: Reservation) =>
      (r.status === 'CONFIRMED' || r.status === 'PENDING_PAYMENT') && toTime(r.eventStartsAt) > now;
    const upcoming = visible
      .filter(isActive)
      .sort((a, b) => toTime(a.eventStartsAt) - toTime(b.eventStartsAt));
    const archived = visible
      .filter((r) => !isActive(r))
      .sort((a, b) => toTime(b.eventStartsAt) - toTime(a.eventStartsAt));
    return [
      { key: 'upcoming', title: 'À venir', items: upcoming },
      { key: 'archived', title: 'Archives', items: archived },
    ].filter((g) => g.items.length > 0);
  });

  protected readonly totalTickets = computed(() =>
    this.list()
      .filter((r) => r.status === 'CONFIRMED')
      .reduce((sum, r) => sum + r.quantity, 0),
  );

  protected when(reservation: Reservation): string {
    return relativeDay(reservation.eventStartsAt, this.now());
  }

  protected async search(event: SubmitEvent): Promise<void> {
    event.preventDefault();
    await submit(this.searchForm, async () => {
      this.filter.set('ALL');
      this.searchedEmail.set(this.model().email.trim().toLowerCase());
      return undefined;
    });
  }
}
