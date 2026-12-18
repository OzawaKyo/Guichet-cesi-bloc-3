import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { Service, inject } from '@angular/core';
import { Observable, retry, throwError, timer } from 'rxjs';

const API = '/api/payments';

export type PaymentStatus = 'PENDING' | 'PAID' | 'FAILED' | 'CANCELLED' | 'REFUNDED';

export interface Payment {
  reservationReference: string;
  amount: number;
  currency: string;
  status: PaymentStatus;
  updatedAt: string;
}

/** De quoi afficher Stripe Checkout dans la page (mode intégré). */
export interface EmbeddedCheckout {
  clientSecret: string;
  publishableKey: string;
}

/** Accès HTTP au service Paiement (Stripe Checkout intégré au site). */
@Service()
export class PaymentApi {
  private readonly http = inject(HttpClient);

  /**
   * Ouvre la session Stripe affichée dans le site. Le paiement est créé de façon
   * asynchrone (événement Kafka) : juste après la réservation, le service peut
   * répondre 409 « en préparation », on réessaie alors quelques fois.
   */
  checkout(reference: string): Observable<EmbeddedCheckout> {
    return this.http.post<EmbeddedCheckout>(`${API}/${encodeURIComponent(reference)}/checkout`, {}).pipe(
      retry({
        count: 4,
        delay: (error, attempt) =>
          isPreparing(error) ? timer(attempt * 700) : throwError(() => error),
      }),
    );
  }

  /** Paiement terminé côté Stripe : le service relit l'état de la session chez Stripe. */
  confirm(reference: string): Observable<Payment> {
    return this.http.post<Payment>(`${API}/${encodeURIComponent(reference)}/confirm`, {});
  }
}

function isPreparing(error: unknown): boolean {
  return (
    error instanceof HttpErrorResponse &&
    error.status === 409 &&
    typeof error.error?.detail === 'string' &&
    error.error.detail.includes('préparation')
  );
}

/** Message lisible à partir d'une erreur du service paiement. */
export function paymentErrorMessage(error: unknown): string {
  if (error instanceof HttpErrorResponse) {
    const detail = typeof error.error?.detail === 'string' ? error.error.detail : null;
    if (error.status === 409 && detail) return detail;
    if (error.status === 503) return detail ?? 'Le paiement est momentanément indisponible.';
  }
  return 'Le service de paiement ne répond pas. Réessayez dans un instant.';
}
