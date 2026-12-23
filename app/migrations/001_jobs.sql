CREATE TABLE jobs (
  id           uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  status       text        NOT NULL DEFAULT 'pending'
                           CHECK (status IN ('pending', 'running', 'done', 'failed')),

  -- The work: how many seconds of CPU to burn.
  seconds      integer     NOT NULL CHECK (seconds BETWEEN 1 AND 20),
  result       text,
  last_error   text,

  attempts     integer     NOT NULL DEFAULT 0,
  max_attempts integer     NOT NULL DEFAULT 3,

  -- Set only while running. claim_id is new for every claim, so a worker that lost
  -- its job cannot change it later. locked_by is just for people reading the table.
  claim_id     uuid,
  locked_by    text,
  heartbeat_at timestamptz,

  created_at   timestamptz NOT NULL DEFAULT now(),
  finished_at  timestamptz,

  CHECK ((status = 'running') = (claim_id IS NOT NULL))
);

-- Partial indexes: they hold only the rows the queue looks for, so they stay small
-- however many finished jobs pile up.
CREATE INDEX jobs_pending_idx ON jobs (created_at, id) WHERE status = 'pending';
CREATE INDEX jobs_running_idx ON jobs (heartbeat_at) WHERE status = 'running';
