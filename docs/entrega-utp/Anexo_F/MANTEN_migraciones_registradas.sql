-- MANTEN · Anexo F · Migraciones registradas de producción, en orden de aplicación.
-- Origen: supabase_migrations.schema_migrations, verificado el 02/12/2026.
-- Probar en un proyecto Supabase vacío de ensayo. Este archivo no es un respaldo de datos.
-- Se preservan las sentencias registradas; no se ejecutó una nueva restauración en esta revisión.

-- 20261123233348 · manten_private_schema
create schema manten;
create role manten_api nologin nosuperuser nocreatedb nocreaterole noreplication nobypassrls;
grant manten_api to postgres;
set local search_path to manten, pg_catalog;
-- GyJ Jardines S.A.C. / GyJ Jardines S.A.C.
-- Ejecutar como propietario con el search_path puesto en el esquema de MANTEN.

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  username TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('Administrador', 'Ingeniero', 'Operador', 'Supervisor')),
  active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username_ci ON users (LOWER(username));

CREATE TABLE IF NOT EXISTS works (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  engineer TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('En ejecución', 'Programada', 'Finalizada')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS machines (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  brand TEXT NOT NULL,
  model TEXT NOT NULL,
  work_id UUID NULL REFERENCES works(id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'Operativa' CHECK (status IN ('Operativa', 'En mantenimiento', 'Detenida')),
  hours NUMERIC(12,2) NOT NULL DEFAULT 0 CHECK (hours >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS hours (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  machine_id UUID NOT NULL REFERENCES machines(id) ON DELETE RESTRICT,
  date DATE NOT NULL,
  value NUMERIC(5,2) NOT NULL CHECK (value > 0 AND value <= 24),
  notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS maintenance_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  machine_id UUID NOT NULL REFERENCES machines(id) ON DELETE RESTRICT,
  type TEXT NOT NULL,
  date DATE NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('Programado', 'Realizado', 'Cancelado')),
  responsible TEXT NOT NULL,
  observations TEXT NOT NULL DEFAULT '',
  completed_date DATE NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS downtimes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  machine_id UUID NOT NULL REFERENCES machines(id) ON DELETE RESTRICT,
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ended_at TIMESTAMPTZ NULL,
  reason TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (ended_at IS NULL OR ended_at >= started_at)
);
CREATE UNIQUE INDEX IF NOT EXISTS one_open_downtime_per_machine
  ON downtimes(machine_id) WHERE ended_at IS NULL;

CREATE TABLE IF NOT EXISTS part_uses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  machine_id UUID NOT NULL REFERENCES machines(id) ON DELETE RESTRICT,
  part TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity >= 1),
  date DATE NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS spare_part_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  machine_id UUID NOT NULL REFERENCES machines(id) ON DELETE RESTRICT,
  part TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity >= 1),
  requester TEXT NOT NULL,
  date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'Pendiente' CHECK (status IN ('Pendiente', 'Comprado', 'Cancelado')),
  purchase_date DATE NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_machines_work_id ON machines(work_id);
CREATE INDEX IF NOT EXISTS idx_hours_machine_date ON hours(machine_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_maintenance_machine_date ON maintenance_records(machine_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_downtimes_machine_started ON downtimes(machine_id, started_at DESC);
CREATE INDEX IF NOT EXISTS idx_requests_status_date ON spare_part_requests(status, date DESC);

-- Mantener acumulado de horas coherente aunque se modifique o elimine un registro de horas.
CREATE OR REPLACE FUNCTION maintain_machine_accumulated_hours() RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE machines SET hours = hours + NEW.value, updated_at = NOW() WHERE id = NEW.machine_id;
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.machine_id IS DISTINCT FROM OLD.machine_id THEN
      UPDATE machines SET hours = hours - OLD.value, updated_at = NOW() WHERE id = OLD.machine_id;
      UPDATE machines SET hours = hours + NEW.value, updated_at = NOW() WHERE id = NEW.machine_id;
    ELSE
      UPDATE machines SET hours = hours - OLD.value + NEW.value, updated_at = NOW() WHERE id = NEW.machine_id;
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE machines SET hours = hours - OLD.value, updated_at = NOW() WHERE id = OLD.machine_id;
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql SET search_path FROM CURRENT;

CREATE TRIGGER trg_hours_accumulated
AFTER INSERT OR UPDATE OF machine_id, value OR DELETE ON hours
FOR EACH ROW EXECUTE FUNCTION maintain_machine_accumulated_hours();

CREATE OR REPLACE FUNCTION set_updated_at() RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path FROM CURRENT;

CREATE TRIGGER trg_users_updated_at BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_works_updated_at BEFORE UPDATE ON works FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_machines_updated_at BEFORE UPDATE ON machines FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_maintenance_updated_at BEFORE UPDATE ON maintenance_records FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_requests_updated_at BEFORE UPDATE ON spare_part_requests FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE IF NOT EXISTS app_sessions (
  token_hash TEXT PRIMARY KEY CHECK (length(token_hash) = 64),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_app_sessions_user ON app_sessions(user_id);

CREATE OR REPLACE FUNCTION revoke_account_sessions() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path FROM CURRENT AS $$
BEGIN
  IF OLD.password_hash IS DISTINCT FROM NEW.password_hash
     OR OLD.active IS DISTINCT FROM NEW.active THEN
    DELETE FROM app_sessions WHERE user_id = NEW.id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_users_revoke_sessions
AFTER UPDATE OF password_hash, active ON users
FOR EACH ROW EXECUTE FUNCTION revoke_account_sessions();

CREATE OR REPLACE FUNCTION validate_hours_date() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path FROM CURRENT AS $$
BEGIN
  IF NEW.date > (CURRENT_TIMESTAMP AT TIME ZONE 'America/Lima')::date THEN
    RAISE EXCEPTION 'La fecha de uso no puede ser futura.'
      USING ERRCODE = '23514', CONSTRAINT = 'hours_date_not_future';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_hours_validate_date
BEFORE INSERT OR UPDATE OF date ON hours
FOR EACH ROW EXECUTE FUNCTION validate_hours_date();

CREATE OR REPLACE FUNCTION validate_maintenance_completion() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path FROM CURRENT AS $$
BEGIN
  IF NEW.status = 'Realizado' AND NEW.completed_date IS NULL THEN
    RAISE EXCEPTION 'Registra la fecha de realización del mantenimiento.'
      USING ERRCODE = '23514', CONSTRAINT = 'maintenance_completion_required';
  END IF;
  IF NEW.status <> 'Realizado' THEN
    NEW.completed_date := NULL;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_maintenance_validate_completion
BEFORE INSERT OR UPDATE OF status, completed_date ON maintenance_records
FOR EACH ROW EXECUTE FUNCTION validate_maintenance_completion();

CREATE INDEX IF NOT EXISTS idx_maintenance_scheduled
  ON maintenance_records(machine_id) WHERE status = 'Programado';
CREATE INDEX IF NOT EXISTS idx_part_uses_machine ON part_uses(machine_id);
CREATE INDEX IF NOT EXISTS idx_spare_requests_machine ON spare_part_requests(machine_id);

ALTER TABLE machines ADD COLUMN IF NOT EXISTS description TEXT NOT NULL DEFAULT '';

CREATE OR REPLACE VIEW machine_overview WITH (security_invoker = true) AS
SELECT m.id, m.code, m.name, m.type, m.brand, m.model, m.work_id,
  CASE
    WHEN EXISTS (SELECT 1 FROM downtimes d WHERE d.machine_id = m.id AND d.ended_at IS NULL)
      THEN 'Detenida'
    WHEN EXISTS (SELECT 1 FROM maintenance_records r WHERE r.machine_id = m.id AND r.status = 'Programado')
      THEN 'En mantenimiento'
    ELSE 'Operativa'
  END AS status,
  m.hours, m.created_at, m.updated_at, m.description
FROM machines m;

-- Las tablas nuevas viven en un esquema privado y solo el servidor obtiene acceso.
create table login_windows (
  bucket text primary key,
  window_started timestamptz not null,
  attempts integer not null
);
grant usage on schema manten to manten_api;
do $$
declare
  relation text;
begin
  foreach relation in array array[
    'users', 'works', 'machines', 'hours', 'maintenance_records',
    'downtimes', 'part_uses', 'spare_part_requests', 'app_sessions', 'login_windows'
  ] loop
    execute format('alter table manten.%I enable row level security', relation);
    execute format('create policy manten_server on manten.%I to manten_api using (true) with check (true)', relation);
    execute format('grant select, insert, update, delete on manten.%I to manten_api', relation);
  end loop;
end
$$;
grant select on manten.machine_overview to manten_api;

-- 20261125032403 · manten_roles_and_machine_status
UPDATE manten.users SET role = 'Operador', active = false WHERE role = 'Supervisor';
ALTER TABLE manten.users DROP CONSTRAINT users_role_check,
  ADD CONSTRAINT users_role_check CHECK (role IN ('Administrador', 'Ingeniero', 'Operador'));
CREATE OR REPLACE VIEW manten.machine_overview WITH (security_invoker = true) AS
SELECT m.id, m.code, m.name, m.type, m.brand, m.model, m.work_id,
  CASE
    WHEN EXISTS (SELECT 1 FROM manten.downtimes d WHERE d.machine_id = m.id AND d.ended_at IS NULL)
      THEN 'Detenida'
    WHEN EXISTS (SELECT 1 FROM manten.maintenance_records r WHERE r.machine_id = m.id AND r.status = 'Programado')
      THEN 'En mantenimiento'
    ELSE m.status
  END AS status,
  m.hours, m.created_at, m.updated_at, m.description, m.status AS operational_status
FROM manten.machines m;

-- 20261125032641 · manten_work_assignments_settings_and_audit
CREATE TABLE manten.work_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES manten.users(id) ON DELETE CASCADE,
  work_id uuid NOT NULL REFERENCES manten.works(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, work_id)
);
-- El operador de demostración conserva acceso a las obras existentes.
INSERT INTO manten.work_assignments (user_id, work_id)
SELECT u.id, w.id FROM manten.users u CROSS JOIN manten.works w
WHERE u.username = 'operador' AND u.role = 'Operador' AND u.active;

CREATE TABLE manten.app_settings (
  id uuid PRIMARY KEY DEFAULT 'ab93c949-6459-46f6-9010-b336ca088a20',
  maintenance_threshold integer NOT NULL DEFAULT 250 CHECK (maintenance_threshold BETWEEN 1 AND 100000),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (id = 'ab93c949-6459-46f6-9010-b336ca088a20')
);
INSERT INTO manten.app_settings DEFAULT VALUES;

CREATE TABLE manten.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor text NOT NULL,
  action text NOT NULL,
  resource text NOT NULL,
  record_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE manten.work_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE manten.app_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE manten.audit_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY assignment_access ON manten.work_assignments FOR ALL TO manten_api USING (true) WITH CHECK (true);
CREATE POLICY settings_access ON manten.app_settings FOR ALL TO manten_api USING (true) WITH CHECK (true);
CREATE POLICY audit_access ON manten.audit_events FOR ALL TO manten_api USING (true) WITH CHECK (true);
GRANT SELECT, INSERT, DELETE ON manten.work_assignments TO manten_api;
GRANT SELECT, UPDATE ON manten.app_settings TO manten_api;
GRANT SELECT, INSERT ON manten.audit_events TO manten_api;

CREATE FUNCTION manten.audit_manten_change() RETURNS trigger
LANGUAGE plpgsql SET search_path = manten, pg_catalog AS $$
DECLARE
  actor_name text := nullif(current_setting('manten.actor', true), '');
BEGIN
  IF actor_name IS NOT NULL THEN
    INSERT INTO audit_events (actor, action, resource, record_id)
    VALUES (actor_name, TG_OP, TG_TABLE_NAME, CASE WHEN TG_OP = 'DELETE' THEN OLD.id ELSE NEW.id END);
  END IF;
  RETURN NULL;
END;
$$;
DO $$
DECLARE name text;
BEGIN
  FOREACH name IN ARRAY ARRAY['users', 'works', 'machines', 'hours', 'downtimes',
    'maintenance_records', 'part_uses', 'spare_part_requests', 'work_assignments', 'app_settings']
  LOOP
    EXECUTE format('CREATE TRIGGER audit_manten_change AFTER INSERT OR UPDATE OR DELETE ON manten.%I
      FOR EACH ROW EXECUTE FUNCTION manten.audit_manten_change()', name);
  END LOOP;
END;
$$;

-- 20261125151631 · manten_review_fixes
ALTER TABLE manten.works ADD COLUMN engineer_id uuid REFERENCES manten.users(id) ON DELETE SET NULL;
UPDATE manten.works w SET engineer_id = u.id
FROM manten.users u
WHERE u.role = 'Ingeniero' AND u.active AND lower(w.engineer) = lower(u.name)
  AND (SELECT count(*) FROM manten.users WHERE role='Ingeniero' AND active AND lower(name)=lower(u.name)) = 1;

CREATE VIEW manten.active_engineers WITH (security_invoker = true) AS
SELECT id, name, created_at FROM manten.users WHERE role = 'Ingeniero' AND active;
GRANT SELECT ON manten.active_engineers TO manten_api;

CREATE SEQUENCE manten.work_code_seq MAXVALUE 999999;
SELECT setval('manten.work_code_seq',
  greatest(1, coalesce(max(substring(code from 4)::integer), 0)),
  count(*) > 0)
FROM manten.works WHERE code ~ '^OB-[0-9]{1,6}$';
GRANT USAGE ON SEQUENCE manten.work_code_seq TO manten_api;

CREATE FUNCTION manten.prepare_work() RETURNS trigger
LANGUAGE plpgsql SET search_path = manten, pg_catalog AS $$
DECLARE code_number text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    code_number := nextval('work_code_seq')::text;
    NEW.code := 'OB-' || lpad(code_number, greatest(3, length(code_number)), '0');
  END IF;
  IF NEW.engineer_id IS NOT NULL THEN
    SELECT name INTO NEW.engineer FROM users
      WHERE id = NEW.engineer_id AND role = 'Ingeniero' AND active FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Selecciona un ingeniero activo.'; END IF;
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER prepare_work BEFORE INSERT OR UPDATE OF engineer_id ON manten.works
FOR EACH ROW EXECUTE FUNCTION manten.prepare_work();

CREATE FUNCTION manten.protect_admin_access() RETURNS trigger
LANGUAGE plpgsql SET search_path = manten, pg_catalog AS $$
DECLARE previous_admin boolean := false;
next_admin boolean := false;
active_count integer;
BEGIN
  IF TG_OP <> 'INSERT' THEN previous_admin := OLD.active AND OLD.role = 'Administrador'; END IF;
  IF TG_OP <> 'DELETE' THEN next_admin := NEW.active AND NEW.role = 'Administrador'; END IF;
  IF previous_admin IS DISTINCT FROM next_admin THEN
    PERFORM pg_advisory_xact_lock(87650125);
    SELECT count(*) INTO active_count FROM users WHERE active AND role = 'Administrador';
    IF active_count + next_admin::int - previous_admin::int < 1 THEN
      RAISE EXCEPTION 'Debe quedar al menos un administrador activo.';
    END IF;
    IF active_count + next_admin::int - previous_admin::int > 3 THEN
      RAISE EXCEPTION 'El sistema admite hasta 3 administradores activos.';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER protect_admin_access BEFORE INSERT OR UPDATE OF role, active OR DELETE ON manten.users
FOR EACH ROW EXECUTE FUNCTION manten.protect_admin_access();

CREATE FUNCTION manten.check_operation_limits() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_TABLE_NAME = 'hours' THEN
    IF NEW.date < DATE '2000-01-01' THEN RAISE EXCEPTION 'La fecha de uso debe ser del año 2000 en adelante.'; END IF;
  ELSIF NEW.quantity > 100 THEN
    RAISE EXCEPTION 'Puedes solicitar hasta 100 unidades por solicitud.';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER check_hours_min_date BEFORE INSERT OR UPDATE OF date ON manten.hours
FOR EACH ROW EXECUTE FUNCTION manten.check_operation_limits();
CREATE TRIGGER check_request_quantity BEFORE INSERT OR UPDATE OF quantity ON manten.spare_part_requests
FOR EACH ROW EXECUTE FUNCTION manten.check_operation_limits();

CREATE OR REPLACE VIEW manten.machine_overview WITH (security_invoker = true) AS
SELECT m.id, m.code, m.name, m.type, m.brand, m.model, m.work_id,
  CASE
    WHEN EXISTS (SELECT 1 FROM manten.downtimes d WHERE d.machine_id = m.id AND d.ended_at IS NULL)
      THEN 'Detenida'::text
    WHEN EXISTS (SELECT 1 FROM manten.maintenance_records r WHERE r.machine_id = m.id AND r.status = 'Programado')
      THEN 'En mantenimiento'::text
    ELSE 'Operativa'::text
  END AS status,
  m.hours, m.created_at, m.updated_at, m.description, m.status AS operational_status
FROM manten.machines m;

-- 20261128234824 · manten_work_hours_and_sync
ALTER TABLE manten.downtimes ADD COLUMN maintenance_generated boolean NOT NULL DEFAULT false;
CREATE INDEX IF NOT EXISTS hours_machine_date_idx ON manten.hours(machine_id, date);

CREATE FUNCTION manten.enforce_daily_hours() RETURNS trigger LANGUAGE plpgsql
SET search_path = manten, pg_catalog AS $$
DECLARE daily_hours numeric;
BEGIN
  PERFORM id FROM machines WHERE id IN (NEW.machine_id, CASE WHEN TG_OP = 'UPDATE' THEN OLD.machine_id END)
    ORDER BY id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM machine_overview WHERE id = NEW.machine_id AND status <> 'Operativa') THEN
    RAISE EXCEPTION 'Solo se pueden registrar horas de máquinas operativas.';
  END IF;
  SELECT COALESCE(sum(value), 0) INTO daily_hours FROM hours
    WHERE machine_id = NEW.machine_id AND date = NEW.date AND id <> NEW.id;
  IF NEW.value + daily_hours > 9 THEN
    RAISE EXCEPTION 'El total por máquina y fecha no puede superar 9 horas (08:00 a 17:00).';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER trg_enforce_daily_hours BEFORE INSERT OR UPDATE OF machine_id, date, value
ON manten.hours FOR EACH ROW EXECUTE FUNCTION manten.enforce_daily_hours();

CREATE FUNCTION manten.sync_maintenance_stop(target uuid) RETURNS void LANGUAGE plpgsql
SET search_path = manten, pg_catalog AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM maintenance_records WHERE machine_id = target AND status = 'Programado') THEN
    INSERT INTO downtimes(machine_id, reason, maintenance_generated)
    VALUES (target, 'Mantenimiento programado', true)
    ON CONFLICT (machine_id) WHERE ended_at IS NULL DO NOTHING;
  ELSE
    UPDATE downtimes SET ended_at = greatest(now(), started_at)
    WHERE machine_id = target AND maintenance_generated AND ended_at IS NULL;
  END IF;
END;
$$;

CREATE FUNCTION manten.lock_machine_operation() RETURNS trigger LANGUAGE plpgsql
SET search_path = manten, pg_catalog AS $$
BEGIN
  PERFORM id FROM machines WHERE id IN (
    CASE WHEN TG_OP <> 'DELETE' THEN NEW.machine_id END,
    CASE WHEN TG_OP <> 'INSERT' THEN OLD.machine_id END
  ) ORDER BY id FOR UPDATE;
  IF TG_TABLE_NAME = 'downtimes' AND TG_OP <> 'INSERT' THEN
    IF OLD.maintenance_generated AND OLD.ended_at IS NULL
        AND EXISTS (SELECT 1 FROM maintenance_records WHERE machine_id = OLD.machine_id AND status = 'Programado') THEN
      RAISE EXCEPTION 'Gestiona esta parada desde el mantenimiento programado.';
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER trg_lock_maintenance_machine BEFORE INSERT OR DELETE OR UPDATE OF machine_id, status
ON manten.maintenance_records FOR EACH ROW EXECUTE FUNCTION manten.lock_machine_operation();
CREATE TRIGGER trg_lock_downtime_machine BEFORE INSERT OR DELETE OR UPDATE OF machine_id, ended_at
ON manten.downtimes FOR EACH ROW EXECUTE FUNCTION manten.lock_machine_operation();

CREATE FUNCTION manten.sync_stop_after_operation() RETURNS trigger LANGUAGE plpgsql
SET search_path = manten, pg_catalog AS $$
BEGIN
  IF TG_TABLE_NAME = 'downtimes' THEN
    IF NOT OLD.maintenance_generated AND OLD.ended_at IS NULL THEN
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
$$;
CREATE TRIGGER trg_sync_maintenance_stop AFTER INSERT OR DELETE OR UPDATE OF machine_id, status
ON manten.maintenance_records FOR EACH ROW EXECUTE FUNCTION manten.sync_stop_after_operation();
CREATE TRIGGER trg_sync_after_manual_stop AFTER DELETE OR UPDATE OF machine_id, ended_at
ON manten.downtimes FOR EACH ROW EXECUTE FUNCTION manten.sync_stop_after_operation();

CREATE OR REPLACE VIEW manten.machine_overview WITH (security_invoker = true) AS
SELECT m.id, m.code, m.name, m.type, m.brand, m.model, m.work_id,
  CASE
    WHEN EXISTS (SELECT 1 FROM manten.maintenance_records r WHERE r.machine_id = m.id AND r.status = 'Programado')
      THEN 'En mantenimiento'::text
    WHEN EXISTS (SELECT 1 FROM manten.downtimes d WHERE d.machine_id = m.id AND d.ended_at IS NULL)
      THEN 'Detenida'::text
    ELSE 'Operativa'::text
  END AS status,
  m.hours, m.created_at, m.updated_at, m.description, m.status AS operational_status
FROM manten.machines m;

CREATE FUNCTION manten.validate_machine_assignment() RETURNS trigger LANGUAGE plpgsql
SET search_path = manten, pg_catalog AS $$
DECLARE work_status text;
BEGIN
  IF NEW.work_id IS NULL THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' THEN
    IF NEW.work_id IS NOT DISTINCT FROM OLD.work_id THEN RETURN NEW; END IF;
    IF EXISTS (SELECT 1 FROM machine_overview WHERE id = NEW.id AND status <> 'Operativa') THEN
      RAISE EXCEPTION 'Solo se pueden asignar máquinas operativas.';
    END IF;
  END IF;
  SELECT status INTO work_status FROM works WHERE id = NEW.work_id FOR SHARE;
  IF work_status = 'Finalizada' THEN RAISE EXCEPTION 'No se puede asignar una máquina a una obra finalizada.'; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER trg_validate_machine_assignment BEFORE INSERT OR UPDATE OF work_id ON manten.machines
FOR EACH ROW EXECUTE FUNCTION manten.validate_machine_assignment();

INSERT INTO manten.downtimes(machine_id, reason, maintenance_generated)
SELECT DISTINCT machine_id, 'Mantenimiento programado', true FROM manten.maintenance_records
WHERE status = 'Programado'
ON CONFLICT (machine_id) WHERE ended_at IS NULL DO NOTHING;

-- 20261129002211 · manten_validate_spare_request_dates
ALTER FUNCTION manten.check_operation_limits()
  SET search_path TO manten, pg_catalog;

CREATE FUNCTION manten.validate_spare_request_dates()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO manten, pg_catalog
AS $function$
DECLARE
  lima_today date := (CURRENT_TIMESTAMP AT TIME ZONE 'America/Lima')::date;
BEGIN
  IF NEW.date > lima_today OR NEW.purchase_date > lima_today THEN
    RAISE EXCEPTION 'La fecha no puede ser futura.';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER trg_validate_spare_request_dates
  BEFORE INSERT OR UPDATE OF date, purchase_date ON manten.spare_part_requests
  FOR EACH ROW EXECUTE FUNCTION manten.validate_spare_request_dates();

-- 20261130144522 · manten_purchased_parts_and_downtime_day
ALTER TABLE manten.part_uses
  ADD COLUMN spare_request_id uuid REFERENCES manten.spare_part_requests (id) ON DELETE SET NULL;
CREATE UNIQUE INDEX part_uses_spare_request_idx ON manten.part_uses (spare_request_id);

CREATE FUNCTION manten.default_spare_purchase_date()
RETURNS trigger
LANGUAGE plpgsql SET search_path TO manten, pg_catalog
AS $$
BEGIN
  IF NEW.status = 'Comprado' AND NEW.purchase_date IS NULL THEN
    NEW.purchase_date := (CURRENT_TIMESTAMP AT TIME ZONE 'America/Lima')::date;
  END IF;
  RETURN NEW;
END
$$;

CREATE FUNCTION manten.record_purchased_spare_use()
RETURNS trigger
LANGUAGE plpgsql SET search_path TO manten, pg_catalog
AS $$
BEGIN
  IF NEW.status <> 'Comprado' THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'Comprado' THEN RETURN NEW; END IF;
  END IF;
  INSERT INTO part_uses (machine_id, part, quantity, date, notes, spare_request_id)
  VALUES (NEW.machine_id, NEW.part, NEW.quantity, NEW.purchase_date, 'Uso registrado al marcar la solicitud como comprada.', NEW.id)
  ON CONFLICT (spare_request_id) DO NOTHING;
  RETURN NEW;
END
$$;

CREATE TRIGGER trg_default_spare_purchase_date
  BEFORE INSERT OR UPDATE OF status, purchase_date ON manten.spare_part_requests
  FOR EACH ROW EXECUTE FUNCTION manten.default_spare_purchase_date();

CREATE TRIGGER trg_record_purchased_spare_use
  AFTER INSERT OR UPDATE OF status ON manten.spare_part_requests
  FOR EACH ROW EXECUTE FUNCTION manten.record_purchased_spare_use();

CREATE OR REPLACE FUNCTION manten.lock_machine_operation()
RETURNS trigger
LANGUAGE plpgsql SET search_path TO manten, pg_catalog
AS $$
DECLARE check_start boolean := false;
BEGIN
  PERFORM id FROM machines WHERE id IN (
    CASE WHEN TG_OP <> 'DELETE' THEN NEW.machine_id END,
    CASE WHEN TG_OP <> 'INSERT' THEN OLD.machine_id END
  ) ORDER BY id FOR UPDATE;
  IF TG_TABLE_NAME = 'downtimes' THEN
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
      WHERE d.machine_id = NEW.machine_id AND d.id IS DISTINCT FROM NEW.id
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
$$;

-- 20261130175539 · manten_hours_registered_by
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
