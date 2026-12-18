import { CurrencyPipe, DatePipe, DecimalPipe } from '@angular/common';
import { Component, computed, inject, input, signal } from '@angular/core';
import { Router, RouterLink } from '@angular/router';

import { CatalogueApi } from '../../core/catalogue-api';
import { relativeDay, toTime } from '../../core/time';
import { BookingPanel } from '../../shared/booking-panel/booking-panel';
import { Icon } from '../../shared/icon/icon';
import { Poster } from '../../shared/poster/poster';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe, DecimalPipe, BookingPanel, Icon, Poster],
  selector: 'g-event-detail-page',
  styleUrl: './event-detail-page.scss',
  templateUrl: './event-detail-page.html',
})
export class EventDetailPage {
  private readonly api = inject(CatalogueApi);
  private readonly router = inject(Router);

  /** Paramètre de route « :id », injecté par withComponentInputBinding(). */
  readonly id = input.required<string>();

  private readonly eventId = computed(() => {
    const value = Number(this.id());
    return Number.isInteger(value) && value > 0 ? value : undefined;
  });

  protected readonly event = this.api.eventById(this.eventId);

  protected readonly isPast = computed(() => {
    const e = this.event.value();
    return !!e && toTime(e.startsAt) <= Date.now();
  });
  protected readonly when = computed(() => {
    const e = this.event.value();
    return e ? relativeDay(e.startsAt, Date.now()) : '';
  });
  /** Ouverture des portes : une heure avant le début. */
  protected readonly doorsOpen = computed(() => {
    const e = this.event.value();
    return e ? toTime(e.startsAt) - 3_600_000 : undefined;
  });

  protected readonly confirmingDelete = signal(false);
  protected readonly deleting = signal(false);
  protected readonly deleteError = signal(false);

  protected delete(id: number): void {
    this.deleting.set(true);
    this.deleteError.set(false);
    this.api.deleteEvent(id).subscribe({
      next: () => this.router.navigate(['/']),
      error: () => {
        this.deleting.set(false);
        this.deleteError.set(true);
      },
    });
  }
}
