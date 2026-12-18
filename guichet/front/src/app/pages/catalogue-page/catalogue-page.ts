import { CurrencyPipe, DatePipe } from '@angular/common';
import { Component, DOCUMENT, ElementRef, computed, inject, signal, viewChild } from '@angular/core';
import { toObservable, toSignal } from '@angular/core/rxjs-interop';
import { RouterLink } from '@angular/router';
import { debounceTime, distinctUntilChanged } from 'rxjs';

import { CatalogueApi } from '../../core/catalogue-api';
import { EventCategory, EventSearch } from '../../core/catalogue.models';
import { injectNow, toTime } from '../../core/time';
import { EventCard } from '../../shared/event-card/event-card';
import { Icon } from '../../shared/icon/icon';
import { Poster } from '../../shared/poster/poster';

const DAY = 86_400_000;

@Component({
  imports: [EventCard, Icon, Poster, RouterLink, DatePipe, CurrencyPipe],
  selector: 'g-catalogue-page',
  styleUrl: './catalogue-page.scss',
  templateUrl: './catalogue-page.html',
  host: { '(document:keydown)': 'onShortcut($event)' },
})
export class CataloguePage {
  private readonly api = inject(CatalogueApi);
  private readonly document = inject(DOCUMENT);
  private readonly searchInput = viewChild.required<ElementRef<HTMLInputElement>>('searchInput');
  private readonly now = injectNow(1000);

  protected readonly query = signal('');
  protected readonly category = signal<EventCategory | ''>('');
  protected readonly city = signal('');
  protected readonly page = signal(0);

  /** La saisie n'interroge l'API qu'après 300 ms sans frappe. */
  private readonly debouncedQuery = toSignal(
    toObservable(this.query).pipe(debounceTime(300), distinctUntilChanged()),
    { initialValue: '' },
  );

  private readonly search = computed<EventSearch>(() => ({
    q: this.debouncedQuery(),
    category: this.category(),
    city: this.city(),
    page: this.page(),
  }));

  protected readonly results = this.api.searchEvents(this.search);
  protected readonly categories = this.api.categories();
  protected readonly cities = this.api.cities();

  protected readonly skeletons = [1, 2, 3, 4, 5, 6];
  /** Le bandeau est rendu deux fois de suite pour boucler sans saut. */
  protected readonly tickerRounds = [0, 1];

  protected readonly hasFilters = computed(() => !!this.query() || !!this.category() || !!this.city());

  /** « À la une » : le prochain événement, sur la première page sans filtre. */
  protected readonly spotlight = computed(() => {
    if (this.hasFilters() || this.page() > 0 || !this.results.hasValue()) return undefined;
    return this.results.value().content[0];
  });

  /** La grille ne répète pas l'événement mis à la une. */
  protected readonly gridEvents = computed(() => {
    if (!this.results.hasValue()) return [];
    const content = this.results.value().content;
    return this.spotlight() ? content.slice(1) : content;
  });

  /** Titres qui défilent dans le bandeau. */
  protected readonly ticker = computed(() =>
    this.results.hasValue() ? this.results.value().content.map((e) => `${e.title} — ${e.venue.city}`) : [],
  );

  protected readonly countdown = computed(() => {
    const event = this.spotlight();
    if (!event) return undefined;
    const ms = Math.max(0, toTime(event.startsAt) - this.now());
    return {
      days: Math.floor(ms / DAY),
      hours: Math.floor((ms % DAY) / 3_600_000),
      minutes: Math.floor((ms % 3_600_000) / 60_000),
      seconds: Math.floor((ms % 60_000) / 1000),
    };
  });

  protected readonly pages = computed(() => {
    if (!this.results.hasValue()) return [];
    return Array.from({ length: this.results.value().totalPages }, (_, i) => i);
  });

  protected onQuery(value: string): void {
    this.query.set(value);
    this.page.set(0);
  }

  protected selectCategory(code: EventCategory | ''): void {
    this.category.set(code);
    this.page.set(0);
  }

  protected selectCity(value: string): void {
    this.city.set(value);
    this.page.set(0);
  }

  protected goTo(page: number): void {
    this.page.set(page);
    this.document.getElementById('resultats')?.scrollIntoView({ block: 'start' });
  }

  protected reset(): void {
    this.query.set('');
    this.category.set('');
    this.city.set('');
    this.page.set(0);
  }

  /** « / » place le curseur dans la recherche (sauf pendant une saisie). */
  protected onShortcut(event: KeyboardEvent): void {
    const target = event.target as HTMLElement | null;
    const typing = target?.closest('input, textarea, select, [contenteditable="true"]');
    if (event.key === '/' && !typing && !event.ctrlKey && !event.metaKey) {
      event.preventDefault();
      this.searchInput().nativeElement.focus();
    }
  }
}
