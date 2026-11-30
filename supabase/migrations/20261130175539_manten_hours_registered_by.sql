ALTER TABLE manten.hours
  ADD COLUMN IF NOT EXISTS recorded_by_id uuid REFERENCES manten.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS recorded_by_name text;
UPDATE manten.hours AS h
SET recorded_by_id = u.id,
    recorded_by_name = coalesce(u.name, a.actor)
FROM (
  SELECT DISTINCT ON (record_id) record_id, actor
  FROM manten.audit_events
  WHERE resource = 'hours' AND action = 'INSERT'
  ORDER BY record_id, created_at, id
) AS a LEFT JOIN manten.users AS u ON u.username = a.actor
WHERE h.id = a.record_id AND h.recorded_by_name IS NULL;
