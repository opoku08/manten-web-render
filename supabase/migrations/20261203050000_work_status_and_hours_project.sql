ALTER TABLE manten.works ADD CONSTRAINT works_status_allowed_check
  CHECK (status IN ('En ejecución', 'Programada', 'Detenida', 'Finalizada'));
ALTER TABLE manten.works DROP CONSTRAINT works_status_check;

ALTER TABLE manten.hours ADD COLUMN work_at_registration text;

CREATE FUNCTION manten.capture_hours_work() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.machine_id = OLD.machine_id THEN
    RETURN NEW;
  END IF;
  SELECT coalesce(w.code || ' · ' || w.name, 'Sin obra asignada')
    INTO NEW.work_at_registration
    FROM manten.machines AS m
    LEFT JOIN manten.works AS w ON w.id = m.work_id
    WHERE m.id = NEW.machine_id;
  RETURN NEW;
END;
$$;

CREATE TRIGGER capture_hours_work
  BEFORE INSERT OR UPDATE OF machine_id ON manten.hours
  FOR EACH ROW EXECUTE FUNCTION manten.capture_hours_work();
