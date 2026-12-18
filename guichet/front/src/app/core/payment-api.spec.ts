import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';

import { PaymentApi } from './payment-api';

describe('PaymentApi', () => {
  let api: PaymentApi;
  let http: HttpTestingController;

  beforeEach(() => {
    vi.useFakeTimers();
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    api = TestBed.inject(PaymentApi);
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => {
    http.verify();
    vi.useRealTimers();
  });

  it('réessaie tant que le paiement est « en préparation », puis renvoie la session Stripe', () => {
    let secret: string | undefined;
    api.checkout('G-ABC').subscribe((value) => (secret = value.clientSecret));

    http
      .expectOne('/api/payments/G-ABC/checkout')
      .flush({ detail: 'Le paiement est en préparation' }, { status: 409, statusText: 'Conflict' });
    vi.advanceTimersByTime(700);

    http
      .expectOne('/api/payments/G-ABC/checkout')
      .flush({ clientSecret: 'cs_1_secret', publishableKey: 'pk_test_1' });
    expect(secret).toBe('cs_1_secret');
  });

  it('ne réessaie pas sur un autre conflit', () => {
    let failed = false;
    api.checkout('G-ABC').subscribe({ error: () => (failed = true) });

    http
      .expectOne('/api/payments/G-ABC/checkout')
      .flush({ detail: 'Cette réservation est déjà payée.' }, { status: 409, statusText: 'Conflict' });

    expect(failed).toBe(true);
  });
});
