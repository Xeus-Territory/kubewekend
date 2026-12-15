-- 05-keyvalue-cache-search.sql: run it with  kubectl exec -i -n postgresql-demo <pod> -- psql -d <database> < sql/05-keyvalue-cache-search.sql
-- The README explains every statement. Statements run in order.

CREATE EXTENSION hstore;

CREATE TABLE settings (owner text PRIMARY KEY, kv hstore NOT NULL DEFAULT ''::hstore);
INSERT INTO settings VALUES ('ann', 'theme=>dark, lang=>en'), ('bob', 'theme=>light');

SELECT owner, kv->'theme' AS theme, kv ? 'lang' AS has_lang FROM settings ORDER BY 1;

UPDATE settings SET kv = kv || 'lang=>vi'::hstore WHERE owner = 'bob';
UPDATE settings SET kv = delete(kv, 'lang') WHERE owner = 'ann';

CREATE UNLOGGED TABLE cache (
  key        text PRIMARY KEY,
  value      jsonb NOT NULL,
  expires_at timestamptz NOT NULL
);
CREATE INDEX cache_expires_idx ON cache (expires_at);

-- SET with a time to live: an upsert
INSERT INTO cache (key, value, expires_at)
VALUES ('user:1', '{"name":"ann"}', now() + interval '60 seconds')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, expires_at = EXCLUDED.expires_at;

-- GET: an expired row can still be stored, so always filter on the time
SELECT value FROM cache WHERE key = 'user:1' AND expires_at > now();

-- sweep: run it from a CronJob (pg_cron is not in the image)
DELETE FROM cache WHERE expires_at <= now();

CREATE UNLOGGED TABLE counters (key text PRIMARY KEY, n bigint NOT NULL DEFAULT 0);
INSERT INTO counters VALUES ('hits', 1)
ON CONFLICT (key) DO UPDATE SET n = counters.n + 1 RETURNING n;      -- 1, then 2, then 3

CREATE TABLE sales (day date, amount int);
INSERT INTO sales
  SELECT d::date, (random() * 100)::int FROM generate_series('2026-12-01'::date, '2026-12-10', '1 day') d;

-- a slow query kept as a table, refreshed on demand without blocking readers
CREATE MATERIALIZED VIEW sales_per_week AS
  SELECT date_trunc('week', day) AS week, sum(amount) AS total FROM sales GROUP BY 1;
CREATE UNIQUE INDEX ON sales_per_week (week);       -- required for CONCURRENTLY
REFRESH MATERIALIZED VIEW CONCURRENTLY sales_per_week;

-- load a table back into memory after a restart
CREATE EXTENSION pg_prewarm;
SELECT pg_prewarm('sales');

CREATE EXTENSION pg_trgm;
CREATE EXTENSION unaccent;

CREATE TABLE articles (
  id    serial PRIMARY KEY,
  title text,
  body  text,
  tsv   tsvector GENERATED ALWAYS AS
          (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(body, ''))) STORED
);
CREATE INDEX articles_tsv_gin ON articles USING gin (tsv);
CREATE INDEX articles_title_trgm ON articles USING gin (title gin_trgm_ops);

INSERT INTO articles (title, body) VALUES
  ('Scaling Kubernetes deployments', 'Use the horizontal pod autoscaler to scale a deployment on CPU.'),
  ('PostgreSQL vacuum tuning', 'Autovacuum removes dead rows and keeps the tables healthy.'),
  ('Cooking rice', 'Rinse the rice and simmer it with water.');

SELECT title, round(ts_rank(tsv, q)::numeric, 3) AS rank
FROM articles, websearch_to_tsquery('english', 'scale deployment') q
WHERE tsv @@ q ORDER BY rank DESC;

SELECT title, round(similarity(title, 'postgre vacum')::numeric, 3) AS sim
FROM articles WHERE title % 'postgre vacum' ORDER BY sim DESC;

SELECT unaccent('Crème brûlée');       -- Creme brulee
