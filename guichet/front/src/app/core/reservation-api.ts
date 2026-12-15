import { HttpClient, HttpErrorResponse, HttpParams, httpResource } from '@angular/common/http';
import { Service, Signal, inject } from '@angular/core';
import { Observable } from 'rxjs';

import { Availability, Reservation, ReservationPayload } from './reservation.models';

const API = '/api/reservations';

/** Nombre maximum de billets par réservation (aligné sur le service). */
export const MAX_TICKETS = 10;

/** Accès HTTP au service Réservation. */
@Service()
export class ReservationApi {
  private readonly http = inject(HttpClient);

  availability(eventId: Signal<number | undefined>) {
    return httpResource<Availability>(() => {
      const id = eventId();
      return id === undefined ? undefined : `${API}/availability/${id}`;
    });
  }

  byReference(reference: Signal<string | undefined>) {
    return httpResource<Reservation>(() => {
      const ref = reference();
      return ref ? `${API}/${encodeURIComponent(ref)}` : undefined;
    });
  }

  byEmail(email: Signal<string | undefined>) {
    return httpResource<Reservation[]>(() => {
      const value = email();
      return value ? { url: API, params: new HttpParams().set('email', value) } : undefined;
    });
  }

  /** Lecture ponctuelle (hors signal), ex. pour attendre une confirmation. */
  fetch(reference: string): Observable<Reservation> {
    return this.http.get<Reservation>(`${API}/${encodeURIComponent(reference)}`);
  }

  book(payload: ReservationPayload): Observable<Reservation> {
    return this.http.post<Reservation>(API, payload);
  }

  cancel(reference: string): Observable<Reservation> {
    return this.http.post<Reservation>(`${API}/${encodeURIComponent(reference)}/cancel`, {});
  }
}

/** Message lisible à partir d'une erreur du service (ProblemDetail). */
export function reservationErrorMessage(error: unknown): string {
  if (error instanceof HttpErrorResponse) {
    const detail = typeof error.error?.detail === 'string' ? error.error.detail : null;
    if (error.status === 409 || error.status === 404) return detail ?? 'Réservation impossible.';
    if (error.status === 400) return 'Certaines informations sont invalides. Vérifiez le formulaire.';
    if (error.status === 503) return detail ?? 'Le service catalogue est indisponible, réessayez.';
  }
  return 'Le service de réservation ne répond pas. Réessayez dans un instant.';
}
