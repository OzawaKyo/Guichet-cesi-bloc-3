import { DestroyRef, Signal, inject, signal } from '@angular/core';

/**
 * Heure courante sous forme de signal, rafraîchie toutes les `periodMs`.
 * À appeler dans un contexte d'injection : l'intervalle s'arrête avec le composant.
 */
export function injectNow(periodMs = 1000): Signal<number> {
  const now = signal(Date.now());
  const timer = setInterval(() => now.set(Date.now()), periodMs);
  inject(DestroyRef).onDestroy(() => clearInterval(timer));
  return now.asReadonly();
}

/** Les dates des API sont locales et sans fuseau (« 2027-01-22T20:30:00 »). */
export function toTime(isoLocal: string): number {
  return new Date(isoLocal).getTime();
}

const DAY = 86_400_000;

function startOfDay(time: number): number {
  const d = new Date(time);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

/** « Ce soir », « Demain », « Dans 12 jours », « Passé »… */
export function relativeDay(isoLocal: string, now: number): string {
  const time = toTime(isoLocal);
  if (time <= now) return 'Passé';
  const days = Math.round((startOfDay(time) - startOfDay(now)) / DAY);
  if (days === 0) return new Date(time).getHours() >= 18 ? 'Ce soir' : "Aujourd'hui";
  if (days === 1) return 'Demain';
  if (days < 7) return `Dans ${days} jours`;
  if (days < 14) return 'La semaine prochaine';
  if (days < 60) return `Dans ${Math.round(days / 7)} semaines`;
  return `Dans ${Math.round(days / 30)} mois`;
}

/** Compte à rebours « mm:ss » (ou « h:mm:ss » au-delà d'une heure). */
export function formatCountdown(ms: number): string {
  const total = Math.max(0, Math.ceil(ms / 1000));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  const mm = String(m).padStart(2, '0');
  const ss = String(s).padStart(2, '0');
  return h > 0 ? `${h}:${mm}:${ss}` : `${mm}:${ss}`;
}
