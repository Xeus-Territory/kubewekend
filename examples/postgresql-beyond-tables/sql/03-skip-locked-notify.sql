-- 03-skip-locked-notify.sql: run it with  kubectl exec -i -n postgresql-demo <pod> -- psql -d <database> < sql/03-skip-locked-notify.sql
-- The README explains every statement. Statements run in order.

CREATE TABLE jobs (
  id        bigserial PRIMARY KEY,
  payload   jsonb NOT NULL,
  status    text NOT NULL DEFAULT 'queued',
  locked_at timestamptz
);
CREATE INDEX jobs_queued_idx ON jobs (id) WHERE status = 'queued';

WITH next AS (
  SELECT id FROM jobs WHERE status = 'queued'
  ORDER BY id FOR UPDATE SKIP LOCKED LIMIT 1
)
UPDATE jobs SET status = 'running', locked_at = now()
FROM next WHERE jobs.id = next.id
RETURNING jobs.id, jobs.payload;

UPDATE jobs SET status = 'queued', locked_at = NULL
WHERE status = 'running' AND locked_at < now() - interval '5 minutes'
RETURNING id;

CREATE FUNCTION notify_job() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_notify('new_job', NEW.id::text);
  RETURN NEW;
END $$;

CREATE TRIGGER jobs_notify AFTER INSERT ON jobs
FOR EACH ROW EXECUTE FUNCTION notify_job();
