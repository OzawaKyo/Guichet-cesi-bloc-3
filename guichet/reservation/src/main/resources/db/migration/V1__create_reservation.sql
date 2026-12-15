-- Stock de places par événement. Initialisé à la première réservation avec la
-- capacité de la salle fournie par le service catalogue.
CREATE TABLE event_inventory (
    event_id  BIGINT  PRIMARY KEY,
    capacity  INTEGER NOT NULL CHECK (capacity > 0),
    reserved  INTEGER NOT NULL DEFAULT 0 CHECK (reserved >= 0),
    CONSTRAINT inventory_not_overbooked CHECK (reserved <= capacity)
);

-- Réservations. Les infos de l'événement sont copiées au moment de la
-- réservation : le billet reste lisible même si le catalogue change.
CREATE TABLE reservation (
    id               BIGSERIAL      PRIMARY KEY,
    reference        VARCHAR(12)    NOT NULL UNIQUE,
    event_id         BIGINT         NOT NULL,
    event_title      VARCHAR(150)   NOT NULL,
    event_starts_at  TIMESTAMP      NOT NULL,
    venue_name       VARCHAR(150)   NOT NULL,
    venue_city       VARCHAR(100)   NOT NULL,
    customer_name    VARCHAR(120)   NOT NULL,
    customer_email   VARCHAR(254)   NOT NULL,
    quantity         INTEGER        NOT NULL CHECK (quantity > 0),
    unit_price       NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0),
    total_price      NUMERIC(10, 2) NOT NULL CHECK (total_price >= 0),
    status           VARCHAR(20)    NOT NULL,
    created_at       TIMESTAMP      NOT NULL,
    cancelled_at     TIMESTAMP
);

CREATE INDEX idx_reservation_email ON reservation (customer_email);
CREATE INDEX idx_reservation_event ON reservation (event_id);
