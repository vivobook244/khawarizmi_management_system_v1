-- Phase 1B: inventory movement ledger and atomic manual stock adjustments.
-- Existing balances are recorded as explicit opening balances; no historical
-- purchase/service events are fabricated.

CREATE TABLE public.sparepart_stock_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sparepart_id uuid NOT NULL REFERENCES public.spareparts(id) ON DELETE RESTRICT,
  movement_type text NOT NULL CHECK (movement_type IN (
    'opening_balance','procurement_in','service_out','service_restore',
    'manual_in','manual_out','stock_correction'
  )),
  quantity integer NOT NULL CHECK (quantity > 0),
  balance_before integer NOT NULL CHECK (balance_before >= 0),
  balance_after integer NOT NULL CHECK (balance_after >= 0),
  reference_id uuid,
  reason text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sparepart_stock_movement_balance_delta CHECK (
    (movement_type IN ('opening_balance','procurement_in','service_restore','manual_in')
      AND balance_after - balance_before = quantity)
    OR
    (movement_type IN ('service_out','manual_out')
      AND balance_before - balance_after = quantity)
    OR movement_type = 'stock_correction'
  )
);

CREATE INDEX sparepart_stock_movements_item_created_idx
  ON public.sparepart_stock_movements(sparepart_id, created_at DESC);

ALTER TABLE public.sparepart_stock_movements ENABLE ROW LEVEL SECURITY;
CREATE POLICY sparepart_stock_movements_select_auth
  ON public.sparepart_stock_movements FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.sparepart_stock_movements FROM anon, authenticated;
GRANT SELECT ON public.sparepart_stock_movements TO authenticated;

-- Snapshot the current balances once. These rows are explicitly labelled opening_balance.
INSERT INTO public.sparepart_stock_movements
  (sparepart_id, movement_type, quantity, balance_before, balance_after, reason)
SELECT id, 'opening_balance', stock, 0, stock, 'Saldo awal saat ledger mulai digunakan'
FROM public.spareparts
WHERE stock > 0;

CREATE OR REPLACE FUNCTION public.record_sparepart_stock_movement()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_delta integer;
  v_source text;
  v_reference uuid;
  v_reason text;
  v_actor uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.stock > 0 THEN
      INSERT INTO public.sparepart_stock_movements
        (sparepart_id,movement_type,quantity,balance_before,balance_after,reason,created_by)
      VALUES (NEW.id,'opening_balance',NEW.stock,0,NEW.stock,
        'Saldo awal sparepart baru',auth.uid());
    END IF;
    RETURN NEW;
  END IF;

  v_delta := NEW.stock - OLD.stock;
  IF v_delta = 0 THEN RETURN NEW; END IF;

  v_source := COALESCE(NULLIF(current_setting('app.inventory_source', true), ''), 'stock_correction');
  v_reference := NULLIF(current_setting('app.inventory_reference', true), '')::uuid;
  v_reason := NULLIF(current_setting('app.inventory_reason', true), '');
  v_actor := auth.uid();

  INSERT INTO public.sparepart_stock_movements
    (sparepart_id,movement_type,quantity,balance_before,balance_after,reference_id,reason,created_by)
  VALUES (
    NEW.id,
    CASE
      WHEN v_source = 'procurement_in' THEN 'procurement_in'
      WHEN v_source = 'service_out' THEN 'service_out'
      WHEN v_source = 'service_restore' THEN 'service_restore'
      WHEN v_source = 'manual_in' THEN 'manual_in'
      WHEN v_source = 'manual_out' THEN 'manual_out'
      ELSE 'stock_correction'
    END,
    abs(v_delta), OLD.stock, NEW.stock, v_reference,
    COALESCE(v_reason, CASE WHEN v_source='stock_correction'
      THEN 'Koreksi stok melalui proses sistem' ELSE NULL END),
    v_actor
  );
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_spareparts_stock_movement_insert
AFTER INSERT ON public.spareparts
FOR EACH ROW EXECUTE FUNCTION public.record_sparepart_stock_movement();

CREATE TRIGGER trg_spareparts_stock_movement_update
AFTER UPDATE OF stock ON public.spareparts
FOR EACH ROW WHEN (OLD.stock IS DISTINCT FROM NEW.stock)
EXECUTE FUNCTION public.record_sparepart_stock_movement();

REVOKE ALL ON FUNCTION public.record_sparepart_stock_movement() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.adjust_sparepart_stock(
  p_sparepart_id uuid,
  p_direction text,
  p_quantity integer,
  p_reason text
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_stock integer;
  v_new_stock integer;
  v_source text;
  v_previous_source text;
  v_previous_reason text;
BEGIN
  IF auth.uid() IS NULL OR public.user_role() NOT IN ('admin','technician') THEN
    RAISE EXCEPTION 'Admin atau teknisi diperlukan' USING ERRCODE='42501';
  END IF;
  IF p_direction NOT IN ('add','reduce') OR p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION 'Jenis dan jumlah penyesuaian tidak valid' USING ERRCODE='23514';
  END IF;
  IF NULLIF(trim(p_reason),'') IS NULL THEN
    RAISE EXCEPTION 'Alasan penyesuaian wajib diisi' USING ERRCODE='23514';
  END IF;

  SELECT stock INTO v_stock FROM public.spareparts
  WHERE id=p_sparepart_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Sparepart tidak ditemukan'; END IF;

  v_new_stock := CASE WHEN p_direction='add' THEN v_stock+p_quantity ELSE v_stock-p_quantity END;
  IF v_new_stock < 0 THEN
    RAISE EXCEPTION 'Stok tidak mencukupi' USING ERRCODE='23514';
  END IF;

  v_source := CASE WHEN p_direction='add' THEN 'manual_in' ELSE 'manual_out' END;
  v_previous_source := current_setting('app.inventory_source', true);
  v_previous_reason := current_setting('app.inventory_reason', true);
  PERFORM set_config('app.inventory_source',v_source,true);
  PERFORM set_config('app.inventory_reason',trim(p_reason),true);
  UPDATE public.spareparts SET stock=v_new_stock WHERE id=p_sparepart_id;
  PERFORM set_config('app.inventory_source',COALESCE(v_previous_source,''),true);
  PERFORM set_config('app.inventory_reason',COALESCE(v_previous_reason,''),true);
  RETURN v_new_stock;
END;
$$;

REVOKE ALL ON FUNCTION public.adjust_sparepart_stock(uuid,text,integer,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.adjust_sparepart_stock(uuid,text,integer,text) TO authenticated;

-- Tag service consumption and restoration at the point where the balance changes.
CREATE OR REPLACE FUNCTION public.decrement_sparepart_stock()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE v_prev text;
DECLARE v_prev_ref text;
BEGIN
  IF NEW.quantity IS NULL OR NEW.quantity <= 0 THEN
    RAISE EXCEPTION 'Jumlah pemakaian sparepart harus lebih dari nol' USING ERRCODE='23514';
  END IF;
  v_prev := current_setting('app.inventory_source', true);
  v_prev_ref := current_setting('app.inventory_reference', true);
  PERFORM set_config('app.inventory_source','service_out',true);
  PERFORM set_config('app.inventory_reference',NEW.service_id::text,true);
  UPDATE public.spareparts SET stock=stock-NEW.quantity
  WHERE id=NEW.sparepart_id AND stock>=NEW.quantity;
  IF NOT FOUND THEN RAISE EXCEPTION 'Stok sparepart tidak mencukupi untuk pemakaian ini' USING ERRCODE='23514'; END IF;
  PERFORM set_config('app.inventory_source',COALESCE(v_prev,''),true);
  PERFORM set_config('app.inventory_reference',COALESCE(v_prev_ref,''),true);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.decrement_sparepart_stock() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.restore_sparepart_stock()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE v_prev text;
DECLARE v_prev_ref text;
BEGIN
  v_prev := current_setting('app.inventory_source', true);
  v_prev_ref := current_setting('app.inventory_reference', true);
  PERFORM set_config('app.inventory_source','service_restore',true);
  PERFORM set_config('app.inventory_reference',OLD.service_id::text,true);
  UPDATE public.spareparts SET stock=stock+OLD.quantity WHERE id=OLD.sparepart_id;
  PERFORM set_config('app.inventory_source',COALESCE(v_prev,''),true);
  PERFORM set_config('app.inventory_reference',COALESCE(v_prev_ref,''),true);
  RETURN OLD;
END;
$$;
REVOKE ALL ON FUNCTION public.restore_sparepart_stock() FROM PUBLIC, anon, authenticated;

-- Tag stock increments created by supplier procurement item insertion.
CREATE OR REPLACE FUNCTION public.apply_supplier_purchase_item_stock()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_status text;
  v_prev text;
  v_prev_ref text;
BEGIN
  SELECT status INTO v_status FROM public.supplier_purchases WHERE id=NEW.purchase_id FOR UPDATE;
  IF v_status <> 'posted' THEN RAISE EXCEPTION 'Purchase is not posted'; END IF;

  v_prev := current_setting('app.inventory_source', true);
  v_prev_ref := current_setting('app.inventory_reference', true);
  PERFORM set_config('app.inventory_source','procurement_in',true);
  PERFORM set_config('app.inventory_reference',NEW.purchase_id::text,true);
  UPDATE public.spareparts
    SET stock=stock+NEW.quantity, purchase_price=NEW.unit_cost
    WHERE id=NEW.sparepart_id;
  PERFORM set_config('app.inventory_source',COALESCE(v_prev,''),true);
  PERFORM set_config('app.inventory_reference',COALESCE(v_prev_ref,''),true);

  UPDATE public.supplier_purchases
    SET total_amount=(SELECT COALESCE(SUM(subtotal),0) FROM public.supplier_purchase_items WHERE purchase_id=NEW.purchase_id),
        updated_at=now()
    WHERE id=NEW.purchase_id;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.apply_supplier_purchase_item_stock() FROM PUBLIC, anon, authenticated;
