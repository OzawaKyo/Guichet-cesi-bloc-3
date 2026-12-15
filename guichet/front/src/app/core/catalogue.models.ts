/** Modèles échangés avec le service Catalogue (API Spring Boot). */

export type EventCategory = 'CONCERT' | 'FESTIVAL' | 'THEATRE' | 'HUMOUR' | 'SPORT' | 'CONFERENCE';

export interface Venue {
  id: number;
  name: string;
  city: string;
  address: string | null;
  capacity: number;
}

export interface CatalogueEvent {
  id: number;
  title: string;
  artist: string | null;
  description: string | null;
  category: EventCategory;
  categoryLabel: string;
  /** Date locale ISO, sans fuseau : « 2027-01-22T20:30:00 ». */
  startsAt: string;
  venue: Venue;
  priceFrom: number;
  imageUrl: string | null;
}

export interface Category {
  code: EventCategory;
  label: string;
}

export interface Page<T> {
  content: T[];
  page: number;
  size: number;
  totalElements: number;
  totalPages: number;
}

export interface EventSearch {
  q: string;
  category: EventCategory | '';
  city: string;
  page: number;
}

export interface EventPayload {
  title: string;
  artist: string;
  description: string;
  category: EventCategory;
  startsAt: string;
  venueId: number;
  priceFrom: number;
  imageUrl: string;
}
