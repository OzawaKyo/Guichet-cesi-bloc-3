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
  { path: '**', redirectTo: '' },
];
