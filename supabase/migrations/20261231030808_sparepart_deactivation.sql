-- Phase 1C: deactivate spareparts without deleting inventory history.
ALTER TABLE public.spareparts
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;

COMMENT ON COLUMN public.spareparts.is_active IS
  'Whether the sparepart can be selected for new service or procurement transactions.';

CREATE OR REPLACE FUNCTION public.reject_inactive_sparepart_transaction()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_is_active boolean;
BEGIN
  -- The admin-only update_supplier_purchase RPC rewrites existing purchase lines
  -- inside this transaction. Its UI preserves inactive historical selections.
  IF TG_TABLE_NAME = 'supplier_purchase_items'
     AND current_setting('app.procurement_edit', true) = 'on' THEN
    RETURN NEW;
  END IF;

  SELECT is_active INTO v_is_active
  FROM public.spareparts
  WHERE id = NEW.sparepart_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sparepart tidak ditemukan' USING ERRCODE = '23503';
  END IF;

  IF v_is_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Sparepart sudah nonaktif dan tidak dapat digunakan untuk transaksi baru'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_reject_inactive_service_sparepart
  ON public.service_spareparts;
CREATE TRIGGER trg_reject_inactive_service_sparepart
BEFORE INSERT OR UPDATE OF sparepart_id ON public.service_spareparts
FOR EACH ROW EXECUTE FUNCTION public.reject_inactive_sparepart_transaction();

DROP TRIGGER IF EXISTS trg_reject_inactive_supplier_purchase_item
  ON public.supplier_purchase_items;
CREATE TRIGGER trg_reject_inactive_supplier_purchase_item
BEFORE INSERT OR UPDATE OF sparepart_id ON public.supplier_purchase_items
FOR EACH ROW EXECUTE FUNCTION public.reject_inactive_sparepart_transaction();

REVOKE ALL ON FUNCTION public.reject_inactive_sparepart_transaction()
  FROM PUBLIC, anon, authenticated;
