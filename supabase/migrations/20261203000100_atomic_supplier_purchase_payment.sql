-- Atomic supplier procurement creation with its initial cash payment.
-- The purchase, stock updates, payment row, and finance-ledger trigger all run
-- inside the same PostgreSQL transaction for one RPC request.
--
-- Apply only to the intended Supabase project after confirming the existing
-- create_supplier_purchase and record_supplier_payment functions are present.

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

  IF p_payment_terms = 'cash' AND v_initial_payment <= 0 THEN
    RAISE EXCEPTION 'Pengadaan tunai wajib dibayar penuh';
  END IF;

  IF p_payment_terms = 'credit' AND v_initial_payment <> 0 THEN
    RAISE EXCEPTION 'Pengadaan kredit tidak menerima pembayaran awal pada alur ini';
  END IF;

  v_purchase_id := public.create_supplier_purchase(
    p_supplier_name,
    p_purchase_date,
    p_payment_terms,
    p_notes,
    p_items
  );

  IF p_payment_terms = 'cash' THEN
    SELECT total_amount
      INTO v_total_amount
      FROM public.supplier_purchases
     WHERE id = v_purchase_id;

    IF v_total_amount IS NULL OR v_initial_payment <> v_total_amount THEN
      RAISE EXCEPTION 'Pembayaran tunai harus sama dengan total pengadaan';
    END IF;

    PERFORM public.record_supplier_payment(
      v_purchase_id,
      v_initial_payment,
      p_purchase_date,
      COALESCE(NULLIF(trim(p_payment_method), ''), 'Transfer'),
      COALESCE(NULLIF(trim(p_payment_notes), ''), 'Pembayaran awal saat pengadaan')
    );
  END IF;

  RETURN v_purchase_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_supplier_purchase_with_payment(
  text, date, text, text, jsonb, numeric, text, text
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_supplier_purchase_with_payment(
  text, date, text, text, jsonb, numeric, text, text
) TO authenticated;
