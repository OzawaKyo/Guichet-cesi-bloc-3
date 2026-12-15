import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { CatalogueApi, PAGE_SIZE } from './catalogue-api';
import { EventSearch } from './catalogue.models';

describe('CatalogueApi', () => {
  let api: CatalogueApi;
  let http: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [provideHttpClient(), provideHttpClientTesting()],
    });
    api = TestBed.inject(CatalogueApi);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => http.verify());

  it("n'envoie que les filtres renseignés", () => {
    const search = signal<EventSearch>({ q: '  nova ', category: 'CONCERT', city: '', page: 1 });
    TestBed.runInInjectionContext(() => api.searchEvents(search));
    TestBed.tick();

    const req = http.expectOne((r) => r.url === '/api/events');
    expect(req.request.params.get('q')).toBe('nova');
    expect(req.request.params.get('category')).toBe('CONCERT');
    expect(req.request.params.has('city')).toBe(false);
    expect(req.request.params.get('page')).toBe('1');
    expect(req.request.params.get('size')).toBe(String(PAGE_SIZE));
    req.flush({ content: [], page: 1, size: PAGE_SIZE, totalElements: 0, totalPages: 0 });
  });

  it("ne charge rien tant que l'identifiant est inconnu", () => {
    const id = signal<number | undefined>(undefined);
    TestBed.runInInjectionContext(() => api.eventById(id));
    TestBed.tick();
    http.expectNone('/api/events/undefined');

    id.set(4);
    TestBed.tick();
    http.expectOne('/api/events/4').flush({});
  });
});
