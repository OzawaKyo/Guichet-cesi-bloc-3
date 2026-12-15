-- Un paiement par réservation, créé à la réception de l'événement
-- « reservation.created » publié par le service réservation.
CREATE TABLE payment (
    id                        BIGSERIAL      PRIMARY KEY,
    reservation_reference     VARCHAR(12)    NOT NULL UNIQUE,
    amount                    NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    currency                  VARCHAR(3)     NOT NULL,
    customer_email            VARCHAR(254)   NOT NULL,
    description               VARCHAR(255)   NOT NULL,
    status                    VARCHAR(20)    NOT NULL,
    stripe_session_id         VARCHAR(255)   UNIQUE,
    stripe_payment_intent_id  VARCHAR(255),
    created_at                TIMESTAMP      NOT NULL,
    updated_at                TIMESTAMP      NOT NULL
);
