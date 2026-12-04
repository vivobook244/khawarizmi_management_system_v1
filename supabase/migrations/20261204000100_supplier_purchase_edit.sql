-- Safely revise an existing supplier purchase without rewriting payment history.
-- Item stock is adjusted transactionally: remove old quantities, then the existing
-- AFTER INSERT trigger adds the replacement quantities and refreshes total_amount.

CREATE OR REPLACE FUNCTION public.prevent_supplier_purchase_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF current_setting('app.procurement_edit', true) = 'on' THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'Riwayat item pengadaan tidak dapat diubah atau dihapus';
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_supplier_purchase(
  p_purchase_id uuid,
  p_supplier_name text,
  p_purchase_date date,
  p_payment_terms text,
  p_notes text,
  p_items jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_purchase public.supplier_purchases%ROWTYPE;
  v_item jsonb;
  v_sparepart_id uuid;
  v_name text;
  v_quantity integer;
  v_unit_cost numeric(14,2);
  v_paid numeric(14,2);
  v_new_total numeric(14,2) := 0;
  v_old_item record;
  v_previous_edit_flag text;
BEGIN
  IF auth.uid() IS NULL OR public.user_role() <> 'admin' THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;

  IF NULLIF(trim(p_supplier_name), '') IS NULL THEN
    RAISE EXCEPTION 'Supplier wajib diisi';
  END IF;
  IF p_payment_terms NOT IN ('cash', 'credit') THEN
    RAISE EXCEPTION 'Metode pengadaan tidak valid';
  END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Minimal satu item pengadaan wajib diisi';
  END IF;

  SELECT * INTO v_purchase
  FROM public.supplier_purchases
  WHERE id = p_purchase_id
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Pengadaan tidak ditemukan'; END IF;
  IF v_purchase.status <> 'posted' THEN
    RAISE EXCEPTION 'Pengadaan yang dibatalkan tidak dapat diedit';
  END IF;

  SELECT COALESCE(SUM(amount), 0) INTO v_paid
  FROM public.supplier_payments
  WHERE purchase_id = p_purchase_id;

  -- Validate and total all requested items before changing any stock.
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    IF NULLIF(v_item->>'sparepart_id', '') IS NULL
       OR NULLIF(v_item->>'quantity', '') IS NULL
       OR NULLIF(v_item->>'unit_cost', '') IS NULL THEN
      RAISE EXCEPTION 'Data item pengadaan tidak lengkap';
    END IF;
    v_sparepart_id := (v_item->>'sparepart_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    v_unit_cost := (v_item->>'unit_cost')::numeric(14,2);
    IF v_quantity <= 0 OR v_unit_cost < 0 THEN
      RAISE EXCEPTION 'Qty/harga tidak valid';
    END IF;
    v_new_total := v_new_total + (v_quantity * v_unit_cost);
  END LOOP;

  IF v_new_total > 999999999999.99 THEN
    RAISE EXCEPTION 'Total pengadaan melebihi batas nilai yang didukung';
  END IF;
  IF p_payment_terms = 'cash' AND v_paid <> v_new_total THEN
    RAISE EXCEPTION 'Pengadaan tunai harus tetap sama dengan total pembayaran yang sudah tercatat';
  END IF;
  IF p_payment_terms = 'credit' AND v_paid > v_new_total THEN
    RAISE EXCEPTION 'Total baru tidak boleh lebih kecil dari pembayaran yang sudah tercatat';
  END IF;

  -- Lock all affected spareparts in a stable order to reduce deadlock risk.
  PERFORM s.id
  FROM public.spareparts s
  WHERE s.id IN (
    SELECT i.sparepart_id
    FROM public.supplier_purchase_items i
    WHERE i.purchase_id = p_purchase_id
    UNION
    SELECT (x.value->>'sparepart_id')::uuid
    FROM jsonb_array_elements(p_items) x(value)
  )
  ORDER BY s.id
  FOR UPDATE;

  -- Return the old quantities to stock. Refuse if some stock has already been
  -- consumed, so editing cannot create negative inventory.
  FOR v_old_item IN
    SELECT sparepart_id, SUM(quantity)::integer AS quantity
    FROM public.supplier_purchase_items
    WHERE purchase_id = p_purchase_id
    GROUP BY sparepart_id
    ORDER BY sparepart_id
  LOOP
    UPDATE public.spareparts
    SET stock = stock - v_old_item.quantity
    WHERE id = v_old_item.sparepart_id
      AND stock >= v_old_item.quantity;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Stok sparepart sudah terpakai; pengadaan tidak dapat diedit karena stok tidak mencukupi untuk koreksi';
    END IF;
  END LOOP;

  UPDATE public.supplier_purchases
  SET supplier_name = trim(p_supplier_name),
      purchase_date = COALESCE(p_purchase_date, CURRENT_DATE),
      payment_terms = p_payment_terms,
      notes = p_notes,
      updated_at = now()
  WHERE id = p_purchase_id;

  v_previous_edit_flag := current_setting('app.procurement_edit', true);
  PERFORM set_config('app.procurement_edit', 'on', true);

  DELETE FROM public.supplier_purchase_items
  WHERE purchase_id = p_purchase_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    v_sparepart_id := (v_item->>'sparepart_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    v_unit_cost := (v_item->>'unit_cost')::numeric(14,2);

    SELECT name INTO v_name
    FROM public.spareparts
    WHERE id = v_sparepart_id;
    IF v_name IS NULL THEN
      RAISE EXCEPTION 'Sparepart tidak ditemukan';
    END IF;

    INSERT INTO public.supplier_purchase_items(
      purchase_id, sparepart_id, sparepart_name, quantity, unit_cost
    ) VALUES (
      p_purchase_id, v_sparepart_id, v_name, v_quantity, v_unit_cost
    );
  END LOOP;

  PERFORM set_config(
    'app.procurement_edit',
    COALESCE(v_previous_edit_flag, ''),
    true
  );

  -- Ensure the persisted total exactly matches the submitted lines.
  UPDATE public.supplier_purchases
  SET total_amount = v_new_total, updated_at = now()
  WHERE id = p_purchase_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.update_supplier_purchase(uuid, text, date, text, text, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.update_supplier_purchase(uuid, text, date, text, text, jsonb) FROM anon;
GRANT EXECUTE ON FUNCTION public.update_supplier_purchase(uuid, text, date, text, text, jsonb) TO authenticated;
