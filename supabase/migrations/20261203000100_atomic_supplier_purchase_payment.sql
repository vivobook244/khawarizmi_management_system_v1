-- Atomic supplier procurement creation with its initial cash payment.
-- Also closes the existing direct SECURITY DEFINER RPC entry points so the
-- admin-only policy is enforced by the database, not only by the UI.

CREATE OR REPLACE FUNCTION public.create_supplier_purchase(
  p_supplier_name text,
  p_purchase_date date,
  p_payment_terms text,
  p_notes text,
  p_items jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_purchase_id uuid;
  v_item jsonb;
  v_sparepart_id uuid;
  v_name text;
  v_quantity integer;
  v_unit_cost numeric(14,2);
BEGIN
  IF auth.uid() IS NULL OR public.user_role() <> 'admin' THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;

  IF NULLIF(trim(p_supplier_name), '') IS NULL THEN
    RAISE EXCEPTION 'Supplier wajib diisi';
  END IF;
  IF p_payment_terms NOT IN ('cash','credit') THEN
    RAISE EXCEPTION 'Metode pengadaan tidak valid';
  END IF;
  IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Minimal satu item pengadaan wajib diisi';
  END IF;

  INSERT INTO public.supplier_purchases(supplier_name,purchase_date,payment_terms,notes)
  VALUES(trim(p_supplier_name),COALESCE(p_purchase_date,CURRENT_DATE),p_payment_terms,p_notes)
  RETURNING id INTO v_purchase_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
  LOOP
    v_sparepart_id := (v_item->>'sparepart_id')::uuid;
    v_quantity := (v_item->>'quantity')::integer;
    v_unit_cost := (v_item->>'unit_cost')::numeric(14,2);

    SELECT name INTO v_name
      FROM public.spareparts
     WHERE id = v_sparepart_id
     FOR UPDATE;

    IF v_name IS NULL THEN RAISE EXCEPTION 'Sparepart tidak ditemukan'; END IF;
    IF v_quantity <= 0 OR v_unit_cost < 0 THEN
      RAISE EXCEPTION 'Qty/harga tidak valid';
    END IF;

    INSERT INTO public.supplier_purchase_items(
      purchase_id,sparepart_id,sparepart_name,quantity,unit_cost
    )
    VALUES(v_purchase_id,v_sparepart_id,v_name,v_quantity,v_unit_cost);
  END LOOP;

  RETURN v_purchase_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_supplier_payment(
  p_purchase_id uuid,
  p_amount numeric(14,2),
  p_payment_date date,
  p_payment_method text,
  p_notes text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_total numeric(14,2);
  v_paid numeric(14,2);
  v_payment_id uuid;
BEGIN
  IF auth.uid() IS NULL OR public.user_role() <> 'admin' THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Jumlah pembayaran harus lebih dari nol';
  END IF;

  SELECT total_amount INTO v_total
    FROM public.supplier_purchases
   WHERE id = p_purchase_id AND status = 'posted'
   FOR UPDATE;

  IF v_total IS NULL THEN
    RAISE EXCEPTION 'Pengadaan tidak ditemukan atau tidak aktif';
  END IF;

  SELECT COALESCE(SUM(amount),0) INTO v_paid
    FROM public.supplier_payments
   WHERE purchase_id = p_purchase_id;

  IF v_paid + p_amount > v_total THEN
    RAISE EXCEPTION 'Pembayaran melebihi sisa hutang';
  END IF;

  INSERT INTO public.supplier_payments(
    purchase_id,amount,payment_date,payment_method,notes
  )
  VALUES(
    p_purchase_id,p_amount,COALESCE(p_payment_date,CURRENT_DATE),
    COALESCE(p_payment_method,'Transfer'),p_notes
  )
  RETURNING id INTO v_payment_id;

  RETURN v_payment_id;
END;
$$;

-- Keep role lookup unavailable to anonymous API callers.
REVOKE ALL ON FUNCTION public.user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.user_role() TO authenticated;

-- These RPCs remain callable by signed-in clients, but enforce admin in-body.
REVOKE ALL ON FUNCTION public.create_supplier_purchase(text,date,text,text,jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_supplier_purchase(text,date,text,text,jsonb)
  TO authenticated;

REVOKE ALL ON FUNCTION public.record_supplier_payment(uuid,numeric,date,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_supplier_payment(uuid,numeric,date,text,text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.create_supplier_purchase_with_payment(
  p_supplier_name text,
  p_purchase_date date,
  p_payment_terms text,
  p_notes text,
  p_items jsonb,
  p_initial_payment numeric(14,2),
  p_payment_method text,
  p_payment_notes text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_purchase_id uuid;
  v_total_amount numeric(14,2);
  v_initial_payment numeric(14,2) := COALESCE(p_initial_payment, 0);
BEGIN
  IF auth.uid() IS NULL OR public.user_role() <> 'admin' THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;

  IF p_payment_terms NOT IN ('cash', 'credit') THEN
    RAISE EXCEPTION 'Metode pengadaan tidak valid';
  END IF;
  IF v_initial_payment < 0 THEN
    RAISE EXCEPTION 'Pembayaran awal tidak boleh negatif';
  END IF;
  IF p_payment_terms = 'cash' AND v_initial_payment < 0 THEN
    RAISE EXCEPTION 'Pembayaran tunai tidak valid';
  END IF;
  IF p_payment_terms = 'credit' AND v_initial_payment <> 0 THEN
    RAISE EXCEPTION 'Pengadaan kredit tidak menerima pembayaran awal pada alur ini';
  END IF;

  v_purchase_id := public.create_supplier_purchase(
    p_supplier_name,p_purchase_date,p_payment_terms,p_notes,p_items
  );

  SELECT total_amount INTO v_total_amount
    FROM public.supplier_purchases
   WHERE id = v_purchase_id;

  IF p_payment_terms = 'cash' THEN
    IF v_total_amount IS NULL OR v_initial_payment <> v_total_amount THEN
      RAISE EXCEPTION 'Pembayaran tunai harus sama dengan total pengadaan';
    END IF;

    -- Zero-value stock entries need no payment row; positive totals do.
    IF v_total_amount > 0 THEN
      PERFORM public.record_supplier_payment(
        v_purchase_id,
        v_initial_payment,
        p_purchase_date,
        COALESCE(NULLIF(trim(p_payment_method), ''), 'Transfer'),
        COALESCE(NULLIF(trim(p_payment_notes), ''), 'Pembayaran awal saat pengadaan')
      );
    END IF;
  END IF;

  RETURN v_purchase_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_supplier_purchase_with_payment(
  text,date,text,text,jsonb,numeric,text,text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_supplier_purchase_with_payment(
  text,date,text,text,jsonb,numeric,text,text
) TO authenticated;
