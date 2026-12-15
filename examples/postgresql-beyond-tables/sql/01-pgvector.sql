-- 01-pgvector.sql: run it with  kubectl exec -i -n postgresql-demo <pod> -- psql -d <database> < sql/01-pgvector.sql
-- The README explains every statement. Statements run in order.

CREATE TABLE docs (
  id        bigserial PRIMARY KEY,
  title     text NOT NULL,
  topic     text NOT NULL,
  embedding vector(3) NOT NULL
);

INSERT INTO docs (title, topic, embedding) VALUES
  ('How to scale a Deployment',    'kubernetes', '[0.90, 0.10, 0.00]'),
  ('Rolling updates explained',    'kubernetes', '[0.85, 0.20, 0.05]'),
  ('Tuning PostgreSQL autovacuum', 'database',   '[0.05, 0.90, 0.10]'),
  ('Indexes and query plans',      'database',   '[0.10, 0.85, 0.15]'),
  ('Baking sourdough bread',       'cooking',    '[0.00, 0.10, 0.95]');

SELECT title, round((embedding <=> '[0.88, 0.15, 0.02]')::numeric, 4) AS cosine_distance
FROM docs ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 3;

SELECT title FROM docs WHERE topic = 'database'
ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 1;

-- HNSW: better recall and speed, slower to build, no training step
CREATE INDEX docs_embedding_hnsw ON docs
  USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);

-- IVFFlat: smaller and faster to build, but needs data in the table first
CREATE INDEX docs_embedding_ivf ON docs
  USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100);

SET enable_seqscan = off;
EXPLAIN (COSTS OFF) SELECT title FROM docs ORDER BY embedding <=> '[0.88, 0.15, 0.02]' LIMIT 3;

SELECT '[1,2,3]'::vector(3)::halfvec(3) AS half, binary_quantize('[1,-2,3]'::vector)::text AS bits;
