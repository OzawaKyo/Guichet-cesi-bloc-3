import { Component, computed, inject, signal } from '@angular/core';
import { toObservable, toSignal } from '@angular/core/rxjs-interop';
import { debounceTime, distinctUntilChanged } from 'rxjs';

import { CatalogueApi } from '../../core/catalogue-api';
import { EventCategory, EventSearch } from '../../core/catalogue.models';
import { EventCard } from '../../shared/event-card/event-card';

@Component({
  imports: [EventCard],
  selector: 'g-catalogue-page',
  styleUrl: './catalogue-page.scss',
  templateUrl: './catalogue-page.html',
})
export class CataloguePage {
  private readonly api = inject(CatalogueApi);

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

  protected readonly hasFilters = computed(
    () => !!this.query() || !!this.category() || !!this.city(),
  );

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
  }

  protected reset(): void {
    this.query.set('');
    this.category.set('');
    this.city.set('');
    this.page.set(0);
  }
}
