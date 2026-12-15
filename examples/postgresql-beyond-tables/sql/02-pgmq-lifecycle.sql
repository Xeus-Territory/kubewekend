-- 02-pgmq-lifecycle.sql: run it with  kubectl exec -i -n postgresql-demo <pod> -- psql -d <database> < sql/02-pgmq-lifecycle.sql
-- The README explains every statement. Statements run in order.

SELECT pgmq.create('orders');

SELECT * FROM pgmq.send('orders', '{"order_id": 1, "item": "book"}');
SELECT * FROM pgmq.send_batch('orders', ARRAY['{"order_id": 2}', '{"order_id": 3}']::jsonb[]);

SELECT msg_id, read_ct, message FROM pgmq.read('orders', 30, 1);

SELECT msg_id, read_ct, message FROM pgmq.read('orders', 30, 1);

SELECT pgmq.delete('orders', 1);
SELECT pgmq.archive('orders', 2);

SELECT queue_length, total_messages FROM pgmq.metrics('orders');
SELECT msg_id, message FROM pgmq.a_orders;    -- the archive table

SELECT pgmq.set_vt('orders', 3, 0);
SELECT msg_id, read_ct FROM pgmq.read('orders', 30, 1);    -- message 3 is back
