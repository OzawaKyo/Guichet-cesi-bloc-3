/** Modèles échangés avec le service Réservation (API Spring Boot). */

export type ReservationStatus = 'PENDING_PAYMENT' | 'CONFIRMED' | 'CANCELLED' | 'EXPIRED';

export const STATUS_LABELS: Record<ReservationStatus, string> = {
  PENDING_PAYMENT: 'À payer',
  CONFIRMED: 'Confirmée',
  CANCELLED: 'Annulée',
  EXPIRED: 'Expirée',
};

export interface Reservation {
  reference: string;
  eventId: number;
  eventTitle: string;
  /** Date locale ISO, sans fuseau. */
  eventStartsAt: string;
  venueName: string;
  venueCity: string;
  customerName: string;
  customerEmail: string;
  quantity: number;
  unitPrice: number;
  totalPrice: number;
  status: ReservationStatus;
  createdAt: string;
  cancelledAt: string | null;
  /** Date limite de paiement (statut PENDING_PAYMENT uniquement). */
  paymentDeadline: string | null;
}

export interface Availability {
  eventId: number;
  capacity: number;
  reserved: number;
  remaining: number;
}

export interface ReservationPayload {
  eventId: number;
  customerName: string;
  customerEmail: string;
  quantity: number;
}
