# Khawarizmi Management System — Database Baseline

This document records the schema represented by the existing migrations. It is a reconstruction reference for the **new Supabase project**. It does not authorize applying SQL to the former/live project.

## Migration order

1. `20260826060352_0001_initial_schema.sql`
2. `20261030000100_financial_transactions.sql`
3. `20261030000200_business_payment_history.sql`
4. `20261030000300_activity_based_finance.sql`
5. `20261030000400_supplier_procurement_rpc.sql`

## Table inventory

| Area | Tables / views | Purpose |
|---|---|---|
| Identity | `profiles` | Application profile and role linked to `auth.users` |
| Customers | `customers` | Shared customer directory |
| Repair service | `services`, `service_spareparts` | Service jobs and used parts snapshots |
| Inventory | `spareparts` | Stock, purchase/selling prices and low-stock threshold |
| Software projects | `software_projects`, `rabs`, `rab_items` | Project records and RAB costing |
| Proposals | `proposals`, `proposal_items` | Commercial proposals and line items |
| Invoices | `invoices` | Invoice metadata and payment summary |
| Cash ledger | `financial_transactions` | Cash-basis income and expense records |
| Customer payments | `business_payments` | Service/project payment history |
| Procurement | `supplier_purchases`, `supplier_purchase_items`, `supplier_payments` | Supplier purchases, received stock and supplier payments |
| Procurement view | `supplier_purchase_balances` | Purchase totals, paid amounts and outstanding balances |

## Database routines

- `user_role()`: reads the current user's profile role for policies.
- `handle_new_user()`: creates a profile after Auth signup and currently chooses the first admin by counting existing profiles.
- `decrement_sparepart_stock()` / `restore_sparepart_stock()`: adjust stock when service-part rows are inserted/deleted.
- `sync_business_payment_to_cash_ledger()`: creates an income ledger row for a service/project payment.
- `sync_business_payment_status()`: recalculates service/project payment status after payment insert/delete.
- `recalculate_business_payment_status()`: recalculates status when an agreed total changes.
- `delete_source_business_payments()`: removes linked payment rows when a service/project is deleted.
- `sync_supplier_payment_to_finance()`: creates an expense ledger row for supplier payment.
- `apply_supplier_purchase_item_stock()`: increases stock and updates purchase price when a purchase item is posted.
- `create_supplier_purchase(...)`: creates a supplier purchase and its items atomically.
- `record_supplier_payment(...)`: records a supplier payment after checking outstanding balance.

## Frontend access contract observed

- `profiles`: current user reads their profile to obtain `role`.
- `customers`: shared by service, software project and proposal workflows.
- `services` / `service_spareparts`: admin and technician workflows.
- `spareparts`: admin and technician can create, edit, delete and adjust stock; developer reads stock for operational context.
- `software_projects` / `rabs` / `rab_items`: admin and developer workflows.
- `proposals` / `proposal_items`: admin writes; authenticated application users read.
- `financial_transactions`: admin finance workflow; manual entries are inserted/updated/deleted directly.
- `business_payments`: read and write through service/project payment history; operationally should be restricted to admin and the relevant role.
- `supplier_purchase_balances` / supplier RPCs: admin procurement workflow.
- `invoices`: table exists in the schema; current service/project screens also retain invoice numbers on their source records.

## Security gaps to close in the new project

1. Profile self-update policy currently permits a user to update their own `role`; constrain updates to safe profile columns and reserve role changes for an admin-controlled path.
2. First-admin selection by `count(*) = 0` is race-prone and must be replaced by an explicit, controlled bootstrap process.
3. Financial transactions, business payments and procurement tables currently grant broad authenticated writes in RLS policies; restrict by role.
4. Supplier RPCs are `SECURITY DEFINER` and need explicit execute grants plus in-function role checks. Do not rely on frontend visibility.
5. Trigger/helper functions should have a fixed safe `search_path`, narrowly scoped ownership/privileges, and no unnecessary direct execution grants.
6. Review view security semantics for `supplier_purchase_balances`; it must not bypass intended row access.
7. Ensure table privileges are explicitly granted to the intended API roles and not to `anon`; RLS alone is not a substitute for a least-privilege grant model.
8. Stock operations need integrity protections: prevent negative stock, handle updates to service-part quantities/part IDs, and ensure posted procurement cannot be edited/deleted without a reversal workflow.
9. Reconcile payment totals and status transitions under concurrent writes; enforce outstanding-balance limits transactionally.
10. Test every role against every table, view and RPC using positive and negative cases.

## Decisions retained for the first security pass

- Application roles remain `admin`, `technician`, and `developer`.
- Preserve current UI capability for technicians to manage sparepart master data and adjust stock until the product owner changes that policy.
- Finance and procurement administration are admin-only.
- Shared operational reads remain authenticated-only where the application requires them; no business data is public.
- No production data or credentials are part of this baseline. Seed data stays disabled.

## Important limitation

The existing migrations describe the intended baseline but are not yet a verified, clean-room deployment. Before the new project is used, migrations must be replayed from an empty local Supabase database, the security hardening migration must be added, and role/RPC/trigger tests must pass.
