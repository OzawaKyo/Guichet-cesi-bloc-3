import { HttpErrorResponse, provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { ReservationApi, reservationErrorMessage } from './reservation-api';

describe('ReservationApi', () => {
  let api: ReservationApi;
  let http: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    api = TestBed.inject(ReservationApi);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => http.verify());

  it('ne cherche rien tant que l’e-mail est vide, puis interroge le service', () => {
    const email = signal<string | undefined>(undefined);
    TestBed.runInInjectionContext(() => api.byEmail(email));
    TestBed.tick();
    http.expectNone((r) => r.url === '/api/reservations');

    email.set('alice@example.com');
    TestBed.tick();
    const req = http.expectOne((r) => r.url === '/api/reservations');
    expect(req.request.params.get('email')).toBe('alice@example.com');
    req.flush([]);
  });

  it('envoie la réservation en POST', () => {
    api.book({ eventId: 4, customerName: 'Alice', customerEmail: 'a@b.fr', quantity: 2 }).subscribe();
    const req = http.expectOne('/api/reservations');
    expect(req.request.method).toBe('POST');
    expect(req.request.body.quantity).toBe(2);
    req.flush({});
  });
});

describe('reservationErrorMessage', () => {
  it('reprend le détail renvoyé par le service en cas de conflit', () => {
    const error = new HttpErrorResponse({ status: 409, error: { detail: 'Cet événement est complet.' } });
    expect(reservationErrorMessage(error)).toBe('Cet événement est complet.');
  });

  it('donne un message générique si le service ne répond pas', () => {
    expect(reservationErrorMessage(new HttpErrorResponse({ status: 0 }))).toContain('ne répond pas');
  });
});
