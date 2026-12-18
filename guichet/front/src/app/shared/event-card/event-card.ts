import { CurrencyPipe, DatePipe, NgTemplateOutlet } from '@angular/common';
import { Component, computed, input } from '@angular/core';
import { RouterLink } from '@angular/router';

import { CatalogueEvent } from '../../core/catalogue.models';
import { relativeDay } from '../../core/time';
import { Icon } from '../icon/icon';
import { Poster } from '../poster/poster';

@Component({
  imports: [RouterLink, DatePipe, CurrencyPipe, NgTemplateOutlet, Poster, Icon],
  selector: 'g-event-card',
  styleUrl: './event-card.scss',
  templateUrl: './event-card.html',
})
export class EventCard {
  readonly event = input.required<CatalogueEvent>();
  /** Aperçu (formulaire) : pas de lien ni de transition partagée. */
  readonly preview = input(false);

  protected readonly when = computed(() => relativeDay(this.event().startsAt, Date.now()));
  /** Nom partagé avec l'affiche de la fiche : l'image « s'envole » d'une page à l'autre. */
  protected readonly transitionName = computed(() => (this.preview() ? 'none' : `poster-${this.event().id}`));
}
