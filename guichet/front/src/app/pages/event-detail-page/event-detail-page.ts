import { CurrencyPipe, DatePipe, DecimalPipe } from '@angular/common';
import { Component, computed, inject, input, signal } from '@angular/core';
import { Router, RouterLink } from '@angular/router';

import { CatalogueApi } from '../../core/catalogue-api';
import { BookingPanel } from '../../shared/booking-panel/booking-panel';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe, DecimalPipe, BookingPanel],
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
  protected readonly confirmingDelete = signal(false);
  protected readonly deleting = signal(false);
  protected readonly deleteError = signal(false);

  /** Les dates du catalogue sont locales (sans fuseau), comme new Date('AAAA-MM-JJTHH:mm'). */
  protected isPast(startsAt: string): boolean {
    return new Date(startsAt).getTime() <= Date.now();
  }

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
