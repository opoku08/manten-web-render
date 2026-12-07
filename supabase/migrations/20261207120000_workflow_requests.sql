CREATE TABLE IF NOT EXISTS manten.workflow_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id uuid NOT NULL REFERENCES manten.users(id) ON DELETE RESTRICT,
  requester_role text NOT NULL CHECK (requester_role IN ('Operador','Ingeniero')),
  request_kind text NOT NULL CHECK (request_kind IN ('machine','administrative')),
  request_type text NOT NULL,
  work_id uuid REFERENCES manten.works(id) ON DELETE RESTRICT,
  current_machine_id uuid REFERENCES manten.machines(id) ON DELETE RESTRICT,
  requested_machine_id uuid REFERENCES manten.machines(id) ON DELETE RESTRICT,
  subject text,
  justification text NOT NULL CHECK (length(btrim(justification)) >= 12 AND length(justification) <= 1000),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','fulfilled')),
  response text,
  reviewed_by uuid REFERENCES manten.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT workflow_request_shape CHECK (
    (request_kind = 'machine' AND requester_role = 'Operador'
      AND request_type IN ('additional','replacement','return')
      AND work_id IS NOT NULL AND subject IS NULL)
    OR
    (request_kind = 'administrative' AND requester_role = 'Ingeniero'
      AND request_type IN ('create','modify','delete','other')
      AND work_id IS NULL AND subject IS NOT NULL
      AND current_machine_id IS NULL AND requested_machine_id IS NULL)
  ),
  CONSTRAINT workflow_machine_request_shape CHECK (
    request_kind <> 'machine'
    OR (request_type = 'additional' AND current_machine_id IS NULL AND requested_machine_id IS NOT NULL)
    OR (request_type = 'replacement' AND current_machine_id IS NOT NULL AND requested_machine_id IS NOT NULL)
    OR (request_type = 'return' AND current_machine_id IS NOT NULL AND requested_machine_id IS NULL)
  )
);
CREATE INDEX IF NOT EXISTS workflow_requests_status_created_idx
  ON manten.workflow_requests (status, created_at DESC);
CREATE INDEX IF NOT EXISTS workflow_requests_requester_created_idx
  ON manten.workflow_requests (requester_id, created_at DESC);
CREATE INDEX IF NOT EXISTS workflow_requests_work_idx
  ON manten.workflow_requests (work_id) WHERE work_id IS NOT NULL;
ALTER TABLE manten.workflow_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON manten.workflow_requests FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON manten.workflow_requests TO service_role;
