-- 04-jsonb-documents.sql: run it with  kubectl exec -i -n postgresql-demo <pod> -- psql -d <database> < sql/04-jsonb-documents.sql
-- The README explains every statement. Statements run in order.

CREATE TABLE orders (
  id  bigserial PRIMARY KEY,
  doc jsonb NOT NULL
);

INSERT INTO orders (doc) VALUES
  ('{"customer":"ann","status":"new","total":30,"items":[{"sku":"book","qty":2}],"tags":["gift","uk"]}'),
  ('{"customer":"bob","status":"paid","total":12,"items":[{"sku":"pen","qty":10}],"tags":["bulk"]}'),
  ('{"customer":"ann","status":"paid","total":20,"items":[{"sku":"pen","qty":1},{"sku":"book","qty":1}],"tags":["uk"]}');

SELECT doc->>'customer' AS customer, (doc->>'total')::int AS total FROM orders ORDER BY id;

SELECT o.id, i->>'sku' AS sku, (i->>'qty')::int AS qty
FROM orders o, jsonb_array_elements(o.doc->'items') i ORDER BY 1, 2;

UPDATE orders
SET doc = jsonb_set(doc, '{status}', '"shipped"') || '{"shipped_by":"dhl"}'
WHERE doc->>'customer' = 'bob'
RETURNING doc;

-- the whole document: supports @>, ?, @? and @@
CREATE INDEX orders_doc_gin ON orders USING gin (doc);

-- smaller and faster, but it does not support the ? operator
CREATE INDEX orders_doc_path ON orders USING gin (doc jsonb_path_ops);

-- one field you filter or sort on a lot
CREATE INDEX orders_customer ON orders ((doc->>'customer'));

ALTER TABLE orders ADD COLUMN customer text GENERATED ALWAYS AS (doc->>'customer') STORED;

ALTER TABLE orders ADD CONSTRAINT doc_has_customer
  CHECK (doc ? 'customer' AND jsonb_typeof(doc->'items') = 'array');
