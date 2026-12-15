import { CurrencyPipe, DatePipe } from '@angular/common';
import { Component, computed, input } from '@angular/core';
import { RouterLink } from '@angular/router';

import { CatalogueEvent } from '../../core/catalogue.models';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe],
  selector: 'g-event-card',
  styleUrl: './event-card.scss',
  templateUrl: './event-card.html',
})
export class EventCard {
  readonly event = input.required<CatalogueEvent>();

  /** Visuel monochrome généré à partir de l'identifiant (aucune image requise). */
  protected readonly artPosition = computed(() => {
    const id = this.event().id;
    return `${(id * 37) % 100}% ${(id * 61) % 100}%`;
  });
}
