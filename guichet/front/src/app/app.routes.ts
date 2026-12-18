import { Routes } from '@angular/router';

export const routes: Routes = [
  {
    path: '',
    title: 'Guichet — Catalogue',
    loadComponent: () => import('./pages/catalogue-page/catalogue-page').then((m) => m.CataloguePage),
  },
  {
    path: 'evenements/nouveau',
    title: 'Guichet — Nouvel événement',
    loadComponent: () => import('./pages/event-form-page/event-form-page').then((m) => m.EventFormPage),
  },
  {
    path: 'evenements/:id',
    title: 'Guichet — Événement',
    loadComponent: () => import('./pages/event-detail-page/event-detail-page').then((m) => m.EventDetailPage),
  },
  {
    path: 'evenements/:id/modifier',
    title: 'Guichet — Modifier un événement',
    loadComponent: () => import('./pages/event-form-page/event-form-page').then((m) => m.EventFormPage),
  },
  {
    path: 'reservations',
    title: 'Guichet — Mes réservations',
    loadComponent: () =>
      import('./pages/my-reservations-page/my-reservations-page').then((m) => m.MyReservationsPage),
  },
  {
    path: 'reservations/:reference',
    title: 'Guichet — Réservation',
    loadComponent: () => import('./pages/reservation-page/reservation-page').then((m) => m.ReservationPage),
  },
  {
    path: 'paiement/retour',
    title: 'Guichet — Paiement',
    loadComponent: () => import('./pages/payment-return-page/payment-return-page').then((m) => m.PaymentReturnPage),
  },
  {
    path: '**',
    title: 'Guichet — Page introuvable',
    loadComponent: () => import('./pages/not-found-page/not-found-page').then((m) => m.NotFoundPage),
  },
];
