CREATE TABLE venue (
    id          BIGSERIAL PRIMARY KEY,
    name        VARCHAR(150) NOT NULL,
    city        VARCHAR(100) NOT NULL,
    address     VARCHAR(255),
    capacity    INTEGER      NOT NULL CHECK (capacity > 0)
);

CREATE TABLE event (
    id          BIGSERIAL PRIMARY KEY,
    title       VARCHAR(150)  NOT NULL,
    artist      VARCHAR(150),
    description VARCHAR(2000),
    category    VARCHAR(30)   NOT NULL,
    starts_at   TIMESTAMP     NOT NULL,
    venue_id    BIGINT        NOT NULL REFERENCES venue (id),
    price_from  NUMERIC(10, 2) NOT NULL CHECK (price_from >= 0),
    image_url   VARCHAR(500)
);

CREATE INDEX idx_event_starts_at ON event (starts_at);
CREATE INDEX idx_event_category ON event (category);
CREATE INDEX idx_event_venue ON event (venue_id);
