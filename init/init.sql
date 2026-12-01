CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.earthquakes (
    event_id text PRIMARY KEY,
    occurred_at timestamptz NOT NULL,
    magnitude double precision NOT NULL,
    place text,
    longitude double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    latitude double precision NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    depth_km double precision NOT NULL
);
