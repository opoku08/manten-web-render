ALTER TABLE manten.workflow_requests
  ADD COLUMN IF NOT EXISTS shift_name text,
  ADD COLUMN IF NOT EXISTS scheduled_start timestamptz,
  ADD COLUMN IF NOT EXISTS scheduled_end timestamptz,
  ADD COLUMN IF NOT EXISTS checked_out_at timestamptz,
  ADD COLUMN IF NOT EXISTS returned_at timestamptz;

-- Preserve older open machine requests with a legacy daytime slot so they can
-- still be reviewed instead of disappearing during the schema change.
UPDATE manten.workflow_requests
SET shift_name = 'mañana',
    scheduled_start = created_at,
    scheduled_end = created_at + interval '8 hours'
WHERE request_kind = 'machine'
  AND request_type IN ('additional', 'replacement')
  AND (shift_name IS NULL OR scheduled_start IS NULL OR scheduled_end IS NULL);

-- Before this change an approval permanently assigned the requested machine
-- to the work. Preserve those historical allocations without treating them as
-- reservations that are still waiting for a return.
ALTER TABLE manten.workflow_requests
  DROP CONSTRAINT IF EXISTS workflow_requests_status_check;

UPDATE manten.workflow_requests
SET status = 'legacy_allocated',
    response = COALESCE(response, 'Asignación anterior conservada al activar reservas por turno.')
WHERE request_kind = 'machine'
  AND request_type IN ('additional', 'replacement')
  AND status = 'approved'
  AND checked_out_at IS NULL;

ALTER TABLE manten.workflow_requests
  ADD CONSTRAINT workflow_requests_status_check
    CHECK (status IN ('pending', 'approved', 'checked_out', 'rejected', 'fulfilled', 'legacy_allocated')),
  ADD CONSTRAINT workflow_requests_shift_shape_check CHECK (
    (
      request_kind = 'machine' AND request_type IN ('additional', 'replacement')
      AND shift_name IS NOT NULL AND scheduled_start IS NOT NULL AND scheduled_end IS NOT NULL
    ) OR (
      (request_kind <> 'machine' OR request_type NOT IN ('additional', 'replacement'))
      AND shift_name IS NULL AND scheduled_start IS NULL AND scheduled_end IS NULL
    )
  ),
  ADD CONSTRAINT workflow_requests_shift_valid_check CHECK (
    shift_name IS NULL OR
    (shift_name IN ('mañana', 'tarde', 'noche') AND scheduled_end > scheduled_start
      AND scheduled_end - scheduled_start <= interval '24 hours')
  );

CREATE UNIQUE INDEX IF NOT EXISTS one_active_machine_shift_reservation
  ON manten.workflow_requests (requested_machine_id)
  WHERE request_kind = 'machine'
    AND request_type IN ('additional', 'replacement')
    AND status IN ('pending', 'approved', 'checked_out');

CREATE INDEX IF NOT EXISTS workflow_requests_overdue_machine_use_idx
  ON manten.workflow_requests (scheduled_end)
  WHERE request_kind = 'machine' AND status = 'checked_out';
