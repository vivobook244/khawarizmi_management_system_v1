ALTER TABLE public.supplier_purchases
  ADD COLUMN IF NOT EXISTS void_reason text,
  ADD COLUMN IF NOT EXISTS voided_at timestamptz,
  ADD COLUMN IF NOT EXISTS voided_by uuid REFERENCES auth.users(id);

CREATE OR REPLACE FUNCTION public.prevent_supplier_purchase_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'Riwayat item pengadaan tidak dapat diubah atau dihapus';
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_supplier_purchase_items ON public.supplier_purchase_items;
CREATE TRIGGER trg_protect_supplier_purchase_items
BEFORE UPDATE OR DELETE ON public.supplier_purchase_items
FOR EACH ROW EXECUTE FUNCTION public.prevent_supplier_purchase_history_mutation();

CREATE OR REPLACE FUNCTION public.prevent_supplier_payment_history_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'Riwayat pembayaran supplier tidak dapat diubah atau dihapus';
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_supplier_payments ON public.supplier_payments;
CREATE TRIGGER trg_protect_supplier_payments
BEFORE UPDATE OR DELETE ON public.supplier_payments
FOR EACH ROW EXECUTE FUNCTION public.prevent_supplier_payment_history_mutation();

CREATE OR REPLACE FUNCTION public.void_supplier_purchase(p_purchase_id uuid, p_reason text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_status text;
  v_payment_count integer;
  v_item record;
BEGIN
  IF auth.uid() IS NULL OR public.user_role() <> 'admin' THEN
    RAISE EXCEPTION 'Admin role required' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(trim(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
  END IF;

  SELECT status INTO v_status
  FROM public.supplier_purchases
  WHERE id = p_purchase_id
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Pengadaan tidak ditemukan'; END IF;
  IF v_status <> 'posted' THEN RAISE EXCEPTION 'Hanya pengadaan aktif yang dapat dibatalkan'; END IF;

  SELECT COUNT(*) INTO v_payment_count
  FROM public.supplier_payments
  WHERE purchase_id = p_purchase_id;
  IF v_payment_count > 0 THEN
    RAISE EXCEPTION 'Pengadaan sudah memiliki pembayaran. Refund harus diproses melalui alur terpisah.';
  END IF;

  FOR v_item IN
    SELECT sparepart_id, SUM(quantity)::integer AS quantity
    FROM public.supplier_purchase_items
    WHERE purchase_id = p_purchase_id
    GROUP BY sparepart_id
    ORDER BY sparepart_id
  LOOP
    UPDATE public.spareparts
    SET stock = stock - v_item.quantity
    WHERE id = v_item.sparepart_id AND stock >= v_item.quantity;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Stok tidak mencukupi untuk membatalkan pengadaan. Periksa pemakaian sparepart terlebih dahulu.';
    END IF;
  END LOOP;

  UPDATE public.supplier_purchases
  SET status = 'void',
      void_reason = trim(p_reason),
      voided_at = now(),
      voided_by = auth.uid(),
      updated_at = now()
  WHERE id = p_purchase_id;
END;
$$;

REVOKE ALL ON FUNCTION public.void_supplier_purchase(uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.void_supplier_purchase(uuid,text) TO authenticated;

-- Keep cancelled purchases out of outstanding supplier debt.
CREATE OR REPLACE VIEW public.supplier_purchase_balances AS
SELECT
  p.id,
  p.supplier_name,
  p.purchase_date,
  p.payment_terms,
  p.total_amount,
  COALESCE(SUM(pay.amount), 0::numeric)::numeric(14,2) AS paid_amount,
  CASE
    WHEN p.status = 'void' THEN 0::numeric(14,2)
    ELSE (p.total_amount - COALESCE(SUM(pay.amount), 0::numeric))::numeric(14,2)
  END AS outstanding_amount,
  p.status
FROM public.supplier_purchases p
LEFT JOIN public.supplier_payments pay ON pay.purchase_id = p.id
GROUP BY p.id;

-- Supplier procurement writes must go through the guarded SECURITY DEFINER RPCs.
DROP POLICY IF EXISTS supplier_purchases_auth_all ON public.supplier_purchases;
DROP POLICY IF EXISTS supplier_purchase_items_auth_all ON public.supplier_purchase_items;
DROP POLICY IF EXISTS supplier_payments_auth_all ON public.supplier_payments;

CREATE POLICY supplier_purchases_admin_all
ON public.supplier_purchases
FOR ALL TO authenticated
USING (public.user_role() = 'admin')
WITH CHECK (public.user_role() = 'admin');

CREATE POLICY supplier_purchase_items_admin_all
ON public.supplier_purchase_items
FOR ALL TO authenticated
USING (public.user_role() = 'admin')
WITH CHECK (public.user_role() = 'admin');

CREATE POLICY supplier_payments_admin_all
ON public.supplier_payments
FOR ALL TO authenticated
USING (public.user_role() = 'admin')
WITH CHECK (public.user_role() = 'admin');

REVOKE INSERT, UPDATE, DELETE ON public.supplier_purchases FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.supplier_purchase_items FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.supplier_payments FROM authenticated;
GRANT SELECT ON public.supplier_purchases TO authenticated;
GRANT SELECT ON public.supplier_purchase_items TO authenticated;
GRANT SELECT ON public.supplier_payments TO authenticated;

-- Make the balance view respect the caller's admin-only table policies.
ALTER VIEW public.supplier_purchase_balances SET (security_invoker = true);
