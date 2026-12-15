import { HttpClient, HttpParams, httpResource } from '@angular/common/http';
import { Service, Signal, inject } from '@angular/core';
import { Observable } from 'rxjs';

import { Category, CatalogueEvent, EventPayload, EventSearch, Page, Venue } from './catalogue.models';

const API = '/api';
export const PAGE_SIZE = 9;

/** Accès HTTP au service Catalogue. */
@Service()
export class CatalogueApi {
  private readonly http = inject(HttpClient);

  /** Recherche réactive : relance la requête à chaque changement des critères. */
  searchEvents(search: Signal<EventSearch>) {
    return httpResource<Page<CatalogueEvent>>(() => {
      const { q, category, city, page } = search();
      let params = new HttpParams().set('page', page).set('size', PAGE_SIZE);
      if (q.trim()) params = params.set('q', q.trim());
      if (category) params = params.set('category', category);
      if (city) params = params.set('city', city);
      return { url: `${API}/events`, params };
    });
  }

  /** Charge un événement ; ne fait rien tant que l'identifiant est indéfini. */
  eventById(id: Signal<number | undefined>) {
    return httpResource<CatalogueEvent>(() => {
      const value = id();
      return value === undefined ? undefined : `${API}/events/${value}`;
    });
  }

  categories() {
    return httpResource<Category[]>(() => `${API}/categories`, { defaultValue: [] });
  }

  cities() {
    return httpResource<string[]>(() => `${API}/venues/cities`, { defaultValue: [] });
  }

  venues() {
    return httpResource<Venue[]>(() => `${API}/venues`, { defaultValue: [] });
  }

  createEvent(payload: EventPayload): Observable<CatalogueEvent> {
    return this.http.post<CatalogueEvent>(`${API}/events`, payload);
  }

  updateEvent(id: number, payload: EventPayload): Observable<CatalogueEvent> {
    return this.http.put<CatalogueEvent>(`${API}/events/${id}`, payload);
  }

  deleteEvent(id: number): Observable<void> {
    return this.http.delete<void>(`${API}/events/${id}`);
  }
}
