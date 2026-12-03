ALTER TABLE manten.hours ADD COLUMN work_id uuid REFERENCES manten.works(id) ON DELETE SET NULL;
ALTER TABLE manten.downtimes ADD COLUMN work_generated boolean NOT NULL DEFAULT false;

UPDATE manten.hours h SET work_id = w.id FROM manten.works w
WHERE split_part(h.work_at_registration, ' · ', 1) = w.code
  AND h.work_at_registration LIKE 'OB-% · %';
CREATE INDEX idx_hours_work_id ON manten.hours(work_id);

DROP INDEX manten.one_open_downtime_per_machine;
CREATE UNIQUE INDEX one_open_downtime_per_machine ON manten.downtimes(machine_id)
  WHERE ended_at IS NULL AND NOT work_generated;
CREATE UNIQUE INDEX one_open_work_stop_per_machine ON manten.downtimes(machine_id)
  WHERE ended_at IS NULL AND work_generated;

CREATE OR REPLACE FUNCTION manten.lock_machine_operation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'manten', 'pg_catalog'
AS $function$
DECLARE check_start boolean := false;
BEGIN
  PERFORM id FROM machines WHERE id IN (
    CASE WHEN TG_OP <> 'DELETE' THEN NEW.machine_id END,
    CASE WHEN TG_OP <> 'INSERT' THEN OLD.machine_id END
  ) ORDER BY id FOR UPDATE;
  IF TG_TABLE_NAME = 'downtimes' THEN
    IF TG_OP = 'DELETE' AND OLD.work_generated THEN RETURN OLD; END IF;
    IF TG_OP <> 'DELETE' AND NEW.work_generated THEN RETURN NEW; END IF;
    IF TG_OP <> 'INSERT' THEN
      IF OLD.maintenance_generated AND OLD.ended_at IS NULL
          AND EXISTS (SELECT 1 FROM maintenance_records WHERE machine_id = OLD.machine_id AND status = 'Programado') THEN
        RAISE EXCEPTION 'Gestiona esta parada desde el mantenimiento programado.';
      END IF;
    END IF;
    IF TG_OP = 'INSERT' THEN
      check_start := NOT NEW.maintenance_generated;
    ELSIF TG_OP = 'UPDATE' THEN
      check_start := NOT NEW.maintenance_generated AND
        (NEW.machine_id, NEW.started_at) IS DISTINCT FROM (OLD.machine_id, OLD.started_at);
    END IF;

    IF check_start AND EXISTS (
      SELECT 1 FROM downtimes d
      WHERE d.machine_id = NEW.machine_id AND NOT d.work_generated AND d.id IS DISTINCT FROM NEW.id
        AND (d.ended_at IS NULL
             OR (d.started_at AT TIME ZONE 'America/Lima')::date =
                (NEW.started_at AT TIME ZONE 'America/Lima')::date)
    ) THEN
      RAISE EXCEPTION 'La máquina ya tiene una parada abierta o una parada registrada en esa fecha (hora de Lima).';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$function$;

CREATE OR REPLACE FUNCTION manten.sync_maintenance_stop(target uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'manten', 'pg_catalog'
AS $function$
BEGIN
  IF EXISTS (SELECT 1 FROM maintenance_records WHERE machine_id = target AND status = 'Programado') THEN
    INSERT INTO downtimes(machine_id, reason, maintenance_generated)
    VALUES (target, 'Mantenimiento programado', true)
    ON CONFLICT (machine_id) WHERE ended_at IS NULL AND NOT work_generated DO NOTHING;
  ELSE
    UPDATE downtimes SET ended_at = greatest(now(), started_at)
    WHERE machine_id = target AND maintenance_generated AND ended_at IS NULL;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION manten.sync_stop_after_operation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'manten', 'pg_catalog'
AS $function$
BEGIN
  IF TG_TABLE_NAME = 'downtimes' THEN
    IF NOT OLD.work_generated AND NOT OLD.maintenance_generated AND OLD.ended_at IS NULL THEN
      PERFORM sync_maintenance_stop(OLD.machine_id);
    END IF;
  ELSE
    IF TG_OP <> 'INSERT' THEN PERFORM sync_maintenance_stop(OLD.machine_id); END IF;
    IF TG_OP <> 'DELETE' THEN
      IF TG_OP = 'INSERT' OR NEW.machine_id IS DISTINCT FROM OLD.machine_id THEN
        PERFORM sync_maintenance_stop(NEW.machine_id);
      END IF;
    END IF;
  END IF;
  RETURN NULL;
END;
$function$;

CREATE OR REPLACE VIEW manten.machine_overview AS  SELECT id,
    code,
    name,
    type,
    brand,
    model,
    work_id,
        CASE
            WHEN EXISTS (SELECT 1 FROM manten.downtimes d
              WHERE d.machine_id = m.id AND d.ended_at IS NULL AND d.work_generated)
              THEN 'Detenida'::text
            WHEN (EXISTS ( SELECT 1
               FROM manten.maintenance_records r
              WHERE ((r.machine_id = m.id) AND (r.status = 'Programado'::text)))) THEN 'En mantenimiento'::text
            WHEN (EXISTS ( SELECT 1
               FROM manten.downtimes d
              WHERE ((d.machine_id = m.id) AND (d.ended_at IS NULL)))) THEN 'Detenida'::text
            ELSE 'Operativa'::text
        END AS status,
    hours,
    created_at,
    updated_at,
    description,
    status AS operational_status
   FROM manten.machines m;

CREATE OR REPLACE FUNCTION manten.capture_hours_work() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
  assigned_work uuid;
  selected_work uuid;
  work_status text;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.machine_id = OLD.machine_id AND NEW.work_id IS NOT DISTINCT FROM OLD.work_id THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.machine_id = OLD.machine_id
      AND NEW.work_id IS NULL AND NOT EXISTS (SELECT 1 FROM manten.works WHERE id = OLD.work_id) THEN
    RETURN NEW;
  END IF;

  SELECT m.work_id INTO assigned_work FROM manten.machines m
    WHERE m.id = NEW.machine_id FOR UPDATE;
  IF assigned_work IS NOT NULL AND NEW.work_id IS NOT NULL AND assigned_work <> NEW.work_id THEN
    RAISE EXCEPTION 'La máquina está asignada a otra obra.';
  END IF;

  selected_work := coalesce(assigned_work, NEW.work_id);
  IF selected_work IS NULL THEN
    RAISE EXCEPTION 'Selecciona la obra donde se trabajó.';
  END IF;
  SELECT w.status, w.code || ' · ' || w.name INTO work_status, NEW.work_at_registration
    FROM manten.works w WHERE w.id = selected_work FOR SHARE;
  IF work_status IS NULL OR work_status NOT IN ('Programada', 'En ejecución') THEN
    RAISE EXCEPTION 'Selecciona una obra activa o programada.';
  END IF;
  NEW.work_id := selected_work;
  RETURN NEW;
END;
$$;

DROP TRIGGER capture_hours_work ON manten.hours;
CREATE TRIGGER capture_hours_work BEFORE INSERT OR UPDATE OF machine_id, work_id ON manten.hours
FOR EACH ROW EXECUTE FUNCTION manten.capture_hours_work();

CREATE OR REPLACE FUNCTION manten.validate_machine_assignment() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
  source_status text;
  target_status text;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    SELECT status INTO source_status FROM manten.works WHERE id = OLD.work_id;
    IF NEW.work_id IS NULL AND source_status = 'Finalizada'
        AND (NEW.name, NEW.type, NEW.brand, NEW.model, NEW.description, NEW.code)
            IS NOT DISTINCT FROM (OLD.name, OLD.type, OLD.brand, OLD.model, OLD.description, OLD.code) THEN
      RETURN NEW;
    END IF;
    IF EXISTS (SELECT 1 FROM manten.machine_overview WHERE id = NEW.id AND status <> 'Operativa') THEN
      RAISE EXCEPTION 'Solo se pueden editar, asignar o liberar máquinas operativas.';
    END IF;
    IF source_status = 'Finalizada' THEN RAISE EXCEPTION 'La obra finalizada es de solo lectura.'; END IF;
    IF NEW.work_id IS NOT DISTINCT FROM OLD.work_id THEN RETURN NEW; END IF;
  END IF;

  IF NEW.work_id IS NOT NULL THEN
    SELECT status INTO target_status FROM manten.works WHERE id = NEW.work_id FOR SHARE;
    IF target_status NOT IN ('En ejecución', 'Programada') THEN
      RAISE EXCEPTION 'Solo se pueden asignar máquinas a obras activas o programadas.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER trg_validate_machine_assignment ON manten.machines;
CREATE TRIGGER trg_validate_machine_assignment BEFORE INSERT OR UPDATE OF work_id, name, type, brand, model, description, code ON manten.machines
FOR EACH ROW EXECUTE FUNCTION manten.validate_machine_assignment();

CREATE FUNCTION manten.validate_assignment_work() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE work_status text;
BEGIN
  SELECT status INTO work_status FROM manten.works WHERE id = NEW.work_id FOR SHARE;
  IF work_status NOT IN ('Programada', 'En ejecución') THEN
    RAISE EXCEPTION 'Solo se pueden asignar operarios a obras activas o programadas.';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER validate_assignment_work BEFORE INSERT OR UPDATE ON manten.work_assignments
FOR EACH ROW EXECUTE FUNCTION manten.validate_assignment_work();

CREATE FUNCTION manten.guard_finalized_work() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF OLD.status = 'Finalizada' THEN RAISE EXCEPTION 'La obra finalizada es de solo lectura.'; END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER guard_finalized_work BEFORE UPDATE OR DELETE ON manten.works
FOR EACH ROW EXECUTE FUNCTION manten.guard_finalized_work();

CREATE FUNCTION manten.sync_work_machine_state(target uuid, work_status text) RETURNS void
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  PERFORM id FROM manten.machines WHERE work_id = target ORDER BY id FOR UPDATE;
  IF work_status = 'Detenida' THEN
    INSERT INTO manten.downtimes(machine_id, reason, work_generated)
      SELECT id, 'Obra detenida', true FROM manten.machines WHERE work_id = target
      ON CONFLICT (machine_id) WHERE ended_at IS NULL AND work_generated DO NOTHING;
  ELSE
    UPDATE manten.downtimes d SET ended_at = greatest(now(), d.started_at)
      FROM manten.machines m WHERE d.machine_id = m.id AND m.work_id = target
      AND d.work_generated AND d.ended_at IS NULL;
  END IF;
  IF work_status = 'Finalizada' THEN
    UPDATE manten.machines SET work_id = NULL WHERE work_id = target;
  END IF;
END;
$$;

CREATE FUNCTION manten.apply_work_status() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  PERFORM manten.sync_work_machine_state(NEW.id, NEW.status);
  RETURN NULL;
END;
$$;
CREATE TRIGGER apply_work_status AFTER UPDATE OF status ON manten.works
FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION manten.apply_work_status();

DO $$
DECLARE work record;
BEGIN
  FOR work IN SELECT id, status FROM manten.works WHERE status IN ('Detenida', 'Finalizada') ORDER BY id
  LOOP
    PERFORM manten.sync_work_machine_state(work.id, work.status);
  END LOOP;
END;
$$;
