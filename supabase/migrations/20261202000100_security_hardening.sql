-- Security hardening for the NEW Supabase project.
-- Apply only after migrations 0001-0004 on a clean database.
-- No changes are made to the former/live Supabase project.

-- ---------------------------------------------------------------------------
-- 1. Role helper: callable by authenticated policies, never by anon/public.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.user_role()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p.role
  FROM public.profiles AS p
  WHERE p.id = auth.uid()
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.user_role() TO authenticated;

-- New signups never self-elect as the first administrator. Bootstrap the
-- first admin explicitly through the trusted project-owner procedure.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, role)
  VALUES (
    NEW.id,
    COALESCE(NULLIF(NEW.raw_user_meta_data->>'full_name', ''), 'New User'),
    'technician'
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Remove broad/default API grants; explicitly grant the app's read surface.
-- ---------------------------------------------------------------------------
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;

GRANT USAGE ON SCHEMA public TO authenticated;

GRANT SELECT ON TABLE
  public.profiles,
  public.customers,
  public.spareparts,
  public.services,
  public.service_spareparts,
  public.software_projects,
  public.rabs,
  public.rab_items,
  public.proposals,
  public.proposal_items,
  public.invoices,
  public.financial_transactions,
  public.business_payments,
  public.supplier_purchases,
  public.supplier_purchase_items,
  public.supplier_payments,
  public.supplier_purchase_balances
TO authenticated;

-- Profile updates are limited at the SQL privilege layer. The role column is
-- intentionally not writable by an ordinary authenticated client.
GRANT UPDATE (full_name, phone) ON public.profiles TO authenticated;

GRANT INSERT, UPDATE, DELETE ON public.customers TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.spareparts TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.services TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.service_spareparts TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.software_projects TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.rabs TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.rab_items TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.proposals TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.proposal_items TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.invoices TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.financial_transactions TO authenticated;
GRANT INSERT, DELETE ON public.business_payments TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.supplier_purchases TO authenticated;
GRANT INSERT, UPDATE, DELETE ON public.supplier_purchase_items TO authenticated;
GRANT INSERT, DELETE ON public.supplier_payments TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. Replace permissive policies with the application's role contract.
-- ---------------------------------------------------------------------------

-- Profiles: authenticated users can read profiles; users can update only
-- their own safe profile columns. No client-side role mutation.
DROP POLICY IF EXISTS "profiles_select_all" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY profiles_select_authenticated
  ON public.profiles FOR SELECT TO authenticated
  USING (true);
CREATE POLICY profiles_update_own_safe_fields
  ON public.profiles FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Customers: shared operational directory.
DROP POLICY IF EXISTS "customers_select_auth" ON public.customers;
DROP POLICY IF EXISTS "customers_insert_role" ON public.customers;
DROP POLICY IF EXISTS "customers_update_role" ON public.customers;
DROP POLICY IF EXISTS "customers_delete_role" ON public.customers;
CREATE POLICY customers_select_authenticated
  ON public.customers FOR SELECT TO authenticated USING (true);
CREATE POLICY customers_write_roles
  ON public.customers FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'technician', 'developer'))
  WITH CHECK (public.user_role() IN ('admin', 'technician', 'developer'));

-- Inventory and repair service: admin + technician.
DROP POLICY IF EXISTS "spareparts_select_auth" ON public.spareparts;
DROP POLICY IF EXISTS "spareparts_insert_role" ON public.spareparts;
DROP POLICY IF EXISTS "spareparts_update_role" ON public.spareparts;
DROP POLICY IF EXISTS "spareparts_delete_role" ON public.spareparts;
CREATE POLICY spareparts_select_authenticated
  ON public.spareparts FOR SELECT TO authenticated USING (true);
CREATE POLICY spareparts_write_admin_technician
  ON public.spareparts FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'technician'))
  WITH CHECK (public.user_role() IN ('admin', 'technician'));

DROP POLICY IF EXISTS "services_select_auth" ON public.services;
DROP POLICY IF EXISTS "services_insert_role" ON public.services;
DROP POLICY IF EXISTS "services_update_role" ON public.services;
DROP POLICY IF EXISTS "services_delete_role" ON public.services;
CREATE POLICY services_select_authenticated
  ON public.services FOR SELECT TO authenticated USING (true);
CREATE POLICY services_write_admin_technician
  ON public.services FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'technician'))
  WITH CHECK (public.user_role() IN ('admin', 'technician'));

DROP POLICY IF EXISTS "service_spareparts_select_auth" ON public.service_spareparts;
DROP POLICY IF EXISTS "service_spareparts_insert_role" ON public.service_spareparts;
DROP POLICY IF EXISTS "service_spareparts_update_role" ON public.service_spareparts;
DROP POLICY IF EXISTS "service_spareparts_delete_role" ON public.service_spareparts;
CREATE POLICY service_spareparts_select_authenticated
  ON public.service_spareparts FOR SELECT TO authenticated USING (true);
CREATE POLICY service_spareparts_write_admin_technician
  ON public.service_spareparts FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'technician'))
  WITH CHECK (public.user_role() IN ('admin', 'technician'));

-- Software development: admin + developer.
DROP POLICY IF EXISTS "projects_select_auth" ON public.software_projects;
DROP POLICY IF EXISTS "projects_insert_role" ON public.software_projects;
DROP POLICY IF EXISTS "projects_update_role" ON public.software_projects;
DROP POLICY IF EXISTS "projects_delete_role" ON public.software_projects;
CREATE POLICY projects_select_authenticated
  ON public.software_projects FOR SELECT TO authenticated USING (true);
CREATE POLICY projects_write_admin_developer
  ON public.software_projects FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'developer'))
  WITH CHECK (public.user_role() IN ('admin', 'developer'));

DROP POLICY IF EXISTS "rabs_select_auth" ON public.rabs;
DROP POLICY IF EXISTS "rabs_insert_role" ON public.rabs;
DROP POLICY IF EXISTS "rabs_update_role" ON public.rabs;
DROP POLICY IF EXISTS "rabs_delete_role" ON public.rabs;
CREATE POLICY rabs_select_authenticated
  ON public.rabs FOR SELECT TO authenticated USING (true);
CREATE POLICY rabs_write_admin_developer
  ON public.rabs FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'developer'))
  WITH CHECK (public.user_role() IN ('admin', 'developer'));

DROP POLICY IF EXISTS "rab_items_select_auth" ON public.rab_items;
DROP POLICY IF EXISTS "rab_items_insert_role" ON public.rab_items;
DROP POLICY IF EXISTS "rab_items_update_role" ON public.rab_items;
DROP POLICY IF EXISTS "rab_items_delete_role" ON public.rab_items;
CREATE POLICY rab_items_select_authenticated
  ON public.rab_items FOR SELECT TO authenticated USING (true);
CREATE POLICY rab_items_write_admin_developer
  ON public.rab_items FOR ALL TO authenticated
  USING (public.user_role() IN ('admin', 'developer'))
  WITH CHECK (public.user_role() IN ('admin', 'developer'));

-- Proposals and invoices: admin writes; authenticated users read.
DROP POLICY IF EXISTS "proposals_select_auth" ON public.proposals;
DROP POLICY IF EXISTS "proposals_insert_admin" ON public.proposals;
DROP POLICY IF EXISTS "proposals_update_admin" ON public.proposals;
DROP POLICY IF EXISTS "proposals_delete_admin" ON public.proposals;
CREATE POLICY proposals_select_authenticated
  ON public.proposals FOR SELECT TO authenticated USING (true);
CREATE POLICY proposals_write_admin
  ON public.proposals FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');

DROP POLICY IF EXISTS "proposal_items_select_auth" ON public.proposal_items;
DROP POLICY IF EXISTS "proposal_items_insert_admin" ON public.proposal_items;
DROP POLICY IF EXISTS "proposal_items_update_admin" ON public.proposal_items;
DROP POLICY IF EXISTS "proposal_items_delete_admin" ON public.proposal_items;
CREATE POLICY proposal_items_select_authenticated
  ON public.proposal_items FOR SELECT TO authenticated USING (true);
CREATE POLICY proposal_items_write_admin
  ON public.proposal_items FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');

DROP POLICY IF EXISTS "invoices_select_auth" ON public.invoices;
DROP POLICY IF EXISTS "invoices_insert_admin" ON public.invoices;
DROP POLICY IF EXISTS "invoices_update_admin" ON public.invoices;
DROP POLICY IF EXISTS "invoices_delete_admin" ON public.invoices;
CREATE POLICY invoices_select_authenticated
  ON public.invoices FOR SELECT TO authenticated USING (true);
CREATE POLICY invoices_write_admin
  ON public.invoices FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');

-- Finance ledger: admin-only manual transaction management.
DROP POLICY IF EXISTS "financial_transactions_select_auth" ON public.financial_transactions;
DROP POLICY IF EXISTS "financial_transactions_insert_auth" ON public.financial_transactions;
DROP POLICY IF EXISTS "financial_transactions_update_auth" ON public.financial_transactions;
DROP POLICY IF EXISTS "financial_transactions_delete_auth" ON public.financial_transactions;
CREATE POLICY financial_transactions_select_admin
  ON public.financial_transactions FOR SELECT TO authenticated
  USING (public.user_role() = 'admin');
CREATE POLICY financial_transactions_write_admin
  ON public.financial_transactions FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');

-- Customer payments: admin, technician for services, developer for projects.
DROP POLICY IF EXISTS "business_payments_select_auth" ON public.business_payments;
DROP POLICY IF EXISTS "business_payments_insert_auth" ON public.business_payments;
DROP POLICY IF EXISTS "business_payments_delete_auth" ON public.business_payments;
CREATE POLICY business_payments_select_allowed_roles
  ON public.business_payments FOR SELECT TO authenticated
  USING (
    public.user_role() = 'admin'
    OR (source_type = 'service' AND public.user_role() = 'technician')
    OR (source_type = 'software_project' AND public.user_role() = 'developer')
  );
CREATE POLICY business_payments_insert_allowed_roles
  ON public.business_payments FOR INSERT TO authenticated
  WITH CHECK (
    public.user_role() = 'admin'
    OR (source_type = 'service' AND public.user_role() = 'technician')
    OR (source_type = 'software_project' AND public.user_role() = 'developer')
  );
CREATE POLICY business_payments_delete_allowed_roles
  ON public.business_payments FOR DELETE TO authenticated
  USING (
    public.user_role() = 'admin'
    OR (source_type = 'service' AND public.user_role() = 'technician')
    OR (source_type = 'software_project' AND public.user_role() = 'developer')
  );

-- Procurement is admin-only.
DROP POLICY IF EXISTS "supplier_purchases_auth_all" ON public.supplier_purchases;
DROP POLICY IF EXISTS "supplier_purchase_items_auth_all" ON public.supplier_purchase_items;
DROP POLICY IF EXISTS "supplier_payments_auth_all" ON public.supplier_payments;
CREATE POLICY supplier_purchases_admin_all
  ON public.supplier_purchases FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');
CREATE POLICY supplier_purchase_items_admin_all
  ON public.supplier_purchase_items FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');
CREATE POLICY supplier_payments_admin_all
  ON public.supplier_payments FOR ALL TO authenticated
  USING (public.user_role() = 'admin')
  WITH CHECK (public.user_role() = 'admin');

-- ---------------------------------------------------------------------------
-- 4. Secure the supplier balance view against owner/RLS bypass.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.supplier_purchase_balances
WITH (security_invoker = true)
AS
SELECT
  p.id,
  p.supplier_name,
  p.purchase_date,
  p.payment_terms,
  p.total_amount,
  COALESCE(SUM(pay.amount), 0)::numeric(14,2) AS paid_amount,
  (p.total_amount - COALESCE(SUM(pay.amount), 0))::numeric(14,2) AS outstanding_amount,
  p.status
FROM public.supplier_purchases AS p
LEFT JOIN public.supplier_payments AS pay ON pay.purchase_id = p.id
GROUP BY p.id;

-- ---------------------------------------------------------------------------
-- 5. Enforce stock floor at the data layer.
-- ---------------------------------------------------------------------------
ALTER TABLE public.spareparts
  ADD CONSTRAINT spareparts_stock_nonnegative CHECK (stock >= 0) NOT VALID;
ALTER TABLE public.spareparts
  VALIDATE CONSTRAINT spareparts_stock_nonnegative;

-- ---------------------------------------------------------------------------
-- 6. SECURITY DEFINER procurement RPCs require an explicit admin role.
-- ---------------------------------------------------------------------------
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
SET search_path = public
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
    IF v_quantity <= 0 OR v_unit_cost < 0 THEN RAISE EXCEPTION 'Qty/harga tidak valid'; END IF;

    INSERT INTO public.supplier_purchase_items(purchase_id,sparepart_id,sparepart_name,quantity,unit_cost)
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
SET search_path = public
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

  INSERT INTO public.supplier_payments(purchase_id,amount,payment_date,payment_method,notes)
  VALUES(p_purchase_id,p_amount,COALESCE(p_payment_date,CURRENT_DATE),COALESCE(p_payment_method,'Transfer'),p_notes)
  RETURNING id INTO v_payment_id;

  RETURN v_payment_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_supplier_purchase(text,date,text,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_supplier_payment(uuid,numeric,date,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_supplier_purchase(text,date,text,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_supplier_payment(uuid,numeric,date,text,text) TO authenticated;

-- Trigger functions are invoked by their triggers, not directly by API users.
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.decrement_sparepart_stock() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.restore_sparepart_stock() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_business_payment_to_cash_ledger() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_business_payment_status() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recalculate_business_payment_status() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.delete_source_business_payments() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_supplier_payment_to_finance() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_supplier_purchase_item_stock() FROM PUBLIC, anon, authenticated;

-- Default privileges are intentionally not changed here; future migrations
-- should grant API privileges explicitly as part of their own review.
