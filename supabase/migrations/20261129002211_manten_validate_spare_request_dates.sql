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
