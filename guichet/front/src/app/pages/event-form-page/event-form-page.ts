import { HttpErrorResponse } from '@angular/common/http';
import { Component, computed, inject, input, linkedSignal, signal } from '@angular/core';
import { FormField, form, max, maxLength, min, required, submit } from '@angular/forms/signals';
import { Router, RouterLink } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { CatalogueApi } from '../../core/catalogue-api';
import { CatalogueEvent, EventCategory, EventPayload } from '../../core/catalogue.models';
import { EventCard } from '../../shared/event-card/event-card';
import { Icon } from '../../shared/icon/icon';

/** Valeurs du formulaire (les champs <select> manipulent des chaînes). */
interface EventFormModel {
  title: string;
  artist: string;
  description: string;
  category: EventCategory | '';
  startsAt: string;
  venueId: string;
  priceFrom: number;
  imageUrl: string;
}

const EMPTY: EventFormModel = {
  title: '',
  artist: '',
  description: '',
  category: '',
  startsAt: '',
  venueId: '',
  priceFrom: 0,
  imageUrl: '',
};

/** Graine stable tirée du titre : l'affiche d'aperçu évolue quand on le tape. */
function hash(text: string): number {
  let h = 2166136261;
  for (const char of text) h = Math.imul(h ^ char.charCodeAt(0), 16777619);
  return (h >>> 0) % 100_000 || 1;
}

/** Date d'exemple de l'aperçu tant qu'aucune date n'est saisie : dans un mois, 20 h 30. */
function sampleDate(): string {
  const d = new Date(Date.now() + 30 * 86_400_000);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T20:30:00`;
}

function toModel(event: CatalogueEvent | undefined): EventFormModel {
  if (!event) return { ...EMPTY };
  return {
    title: event.title,
    artist: event.artist ?? '',
    description: event.description ?? '',
    category: event.category,
    // <input type="datetime-local"> attend « AAAA-MM-JJTHH:mm »
    startsAt: event.startsAt.slice(0, 16),
    venueId: String(event.venue.id),
    priceFrom: event.priceFrom,
    imageUrl: event.imageUrl ?? '',
  };
}

@Component({
  imports: [FormField, RouterLink, EventCard, Icon],
  selector: 'g-event-form-page',
  styleUrl: './event-form-page.scss',
  templateUrl: './event-form-page.html',
})
export class EventFormPage {
  private readonly api = inject(CatalogueApi);
  private readonly router = inject(Router);

  /** Présent uniquement en modification (« /evenements/:id/modifier »). */
  readonly id = input<string>();

  private readonly eventId = computed(() => {
    const value = Number(this.id());
    return Number.isInteger(value) && value > 0 ? value : undefined;
  });

  protected readonly isEdit = computed(() => this.eventId() !== undefined);
  protected readonly existing = this.api.eventById(this.eventId);
  protected readonly categories = this.api.categories();
  protected readonly venues = this.api.venues();

  /** Se remplit automatiquement quand l'événement à modifier est chargé. */
  private readonly model = linkedSignal(() => toModel(this.existing.value()));

  protected readonly eventForm = form(this.model, (f) => {
    required(f.title, { message: 'Le titre est obligatoire.' });
    maxLength(f.title, 150, { message: '150 caractères maximum.' });
    maxLength(f.artist, 150, { message: '150 caractères maximum.' });
    maxLength(f.description, 2000, { message: '2000 caractères maximum.' });
    required(f.category, { message: 'Choisissez une catégorie.' });
    required(f.startsAt, { message: 'La date est obligatoire.' });
    required(f.venueId, { message: 'Choisissez un lieu.' });
    min(f.priceFrom, 0, { message: 'Le prix ne peut pas être négatif.' });
    max(f.priceFrom, 99999999, { message: 'Prix trop élevé.' });
    maxLength(f.imageUrl, 500, { message: '500 caractères maximum.' });
  });

  protected readonly serverError = signal<string | null>(null);

  private readonly sampleStartsAt = sampleDate();

  /** Carte d'aperçu construite à partir de la saisie en cours. */
  protected readonly previewEvent = computed<CatalogueEvent>(() => {
    const value = this.model();
    const category = value.category || 'CONCERT';
    const venue = this.venues.value()?.find((v) => String(v.id) === value.venueId);
    const categoryLabel =
      this.categories.value()?.find((c) => c.code === category)?.label ?? 'Catégorie';
    return {
      id: this.eventId() ?? hash(value.title.trim() || 'guichet'),
      title: value.title.trim(),
      artist: value.artist.trim() || null,
      description: value.description || null,
      category,
      categoryLabel,
      startsAt: value.startsAt ? `${value.startsAt}:00`.slice(0, 19) : this.sampleStartsAt,
      venue: venue ?? { id: 0, name: 'Lieu à choisir', city: '—', address: null, capacity: 0 },
      priceFrom: Number(value.priceFrom) || 0,
      imageUrl: null,
    };
  });

  protected readonly selectedVenue = computed(() =>
    this.venues.value()?.find((v) => String(v.id) === this.model().venueId),
  );

  protected readonly descriptionLength = computed(() => this.model().description.length);

  /** Progression du remplissage des champs obligatoires (pour la jauge). */
  protected readonly completion = computed(() => {
    const v = this.model();
    const done = [v.title.trim(), v.category, v.startsAt, v.venueId].filter(Boolean).length;
    return Math.round((done / 4) * 100);
  });

  protected async save(event: SubmitEvent): Promise<void> {
    event.preventDefault();
    this.serverError.set(null);

    await submit(this.eventForm, async () => {
      const value = this.model();
      const payload: EventPayload = {
        ...value,
        category: value.category as EventCategory,
        venueId: Number(value.venueId),
      };
      const id = this.eventId();
      try {
        const saved = await firstValueFrom(
          id === undefined ? this.api.createEvent(payload) : this.api.updateEvent(id, payload),
        );
        await this.router.navigate(['/evenements', saved.id]);
      } catch (error) {
        this.serverError.set(
          error instanceof HttpErrorResponse && error.status === 400
            ? 'Certaines informations sont invalides. Vérifiez le formulaire.'
            : "L'enregistrement a échoué. Le service catalogue est-il démarré ?",
        );
      }
      return undefined;
    });
  }
}
