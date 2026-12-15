CREATE TABLE IF NOT EXISTS orders (
  id         serial PRIMARY KEY,
  item       text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO orders (item) VALUES ('book'), ('pen'), ('lamp'), ('desk'), ('chair');
