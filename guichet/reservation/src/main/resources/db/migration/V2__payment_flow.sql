-- Paiement : une réservation reste PENDING_PAYMENT jusqu'au paiement (ou expiration).
ALTER TABLE reservation ADD COLUMN payment_deadline TIMESTAMP;

CREATE INDEX idx_reservation_pending ON reservation (payment_deadline) WHERE status = 'PENDING_PAYMENT';
