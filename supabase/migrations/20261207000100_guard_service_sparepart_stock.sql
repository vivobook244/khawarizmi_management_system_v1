-- Phase 1A: prevent service sparepart consumption from making inventory negative.
-- The conditional UPDATE is atomic under PostgreSQL row locking, so concurrent
-- service writes cannot both consume the same remaining stock.

ALTER TABLE public.spareparts
  ADD CONSTRAINT spareparts_stock_nonnegative
  CHECK (stock >= 0) NOT VALID;

ALTER TABLE public.spareparts
  VALIDATE CONSTRAINT spareparts_stock_nonnegative;

CREATE OR REPLACE FUNCTION public.decrement_sparepart_stock()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.quantity IS NULL OR NEW.quantity <= 0 THEN
    RAISE EXCEPTION 'Jumlah pemakaian sparepart harus lebih dari nol'
      USING ERRCODE = '23514';
  END IF;

  UPDATE public.spareparts
  SET stock = stock - NEW.quantity
  WHERE id = NEW.sparepart_id
    AND stock >= NEW.quantity;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Stok sparepart tidak mencukupi untuk pemakaian ini'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.decrement_sparepart_stock() FROM PUBLIC, anon, authenticated;
