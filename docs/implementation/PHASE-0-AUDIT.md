# Phase 0 — Repository & System Audit

## P0.1 — Repository and branch
Status: PASSED

- Repository: `vivobook244/khawarizmi_management_system_v1`
- Branch: `update-system`
- Baseline HEAD: `cade6c6aeeeeef8ff5084c547cffadf9860784ba`
- Baseline commit message: `fix(receipt): show payment date beside signing location`
- This is a GitHub branch inspection; local uncommitted working-tree state was not inspected.

## P0.2 — Frontend architecture
Status: PASSED

### Observed structure
- `src/pages`: Dashboard, Login, Service, Software, Sparepart, Proposal, Finance, Procurement.
- `src/components`: AppLayout, PaymentHistory, reusable modal/form/search/pagination/state/toast components.
- `src/context`: AuthContext and ThemeContext.
- `src/lib`: Supabase client, constants, formatting, exporters.
- React Router routes are wrapped in session-based ProtectedRoute.
- Page components call Supabase directly; a dedicated domain/service/repository layer was not observed in the inspected source.
- AppLayout lists all navigation items without role-based navigation filtering; database RLS must remain the actual authorization boundary.

### Stack
- Vite 5, React 18, JavaScript, React Router 7, Supabase JS 2.
- Tailwind CSS, Lucide, jsPDF, XLSX.
- Scripts include dev, build, lint, preview. No test script was present in package.json.

## P0.3 — Supabase schema and security
Status: IN PROGRESS

### Migrations observed
- `20260826060352_0001_initial_schema.sql`
- `20261030000100_financial_transactions.sql`
- `20261030000200_business_payment_history.sql`
- `20261030000300_activity_based_finance.sql`
- `20261030000400_supplier_procurement_rpc.sql`

### Entities observed
- Core: profiles, customers, spareparts, services, service_spareparts, software_projects, rabs, rab_items, proposals, proposal_items, invoices.
- Finance: financial_transactions, business_payments.
- Procurement: supplier_purchases, supplier_purchase_items, supplier_payments, supplier_purchase_balances view.

### Security findings requiring verification/remediation
1. The initial `profiles_update_own` policy limits updates to the current user's row but does not limit updateable columns. The inspected migration does not show a database-level guard preventing a user from changing their own `role`. Verify actual grants/triggers and prioritize a safe role-management policy.
2. `financial_transactions` policies permit all authenticated users to select, insert, update, and delete rows.
3. Procurement tables use `FOR ALL TO authenticated USING (true) WITH CHECK (true)`, granting broad authenticated write access at the RLS-policy layer.
4. Inspected SECURITY DEFINER RPC definitions do not include explicit caller-role checks or explicit EXECUTE privilege revocations/grants. Confirm effective function privileges and API exposure in the live Supabase project before drawing a runtime conclusion.
5. The tracked `.env` contains only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` variable names. These are browser configuration values, not a service-role secret based on the names; nevertheless remove environment files from Git history/current tracking and manage deploy values via environment settings. Verify actual values/rotation policy privately; do not publish them.
6. No live Supabase policy/grant inspection or runtime authorization test has been performed.

### Integrity paths observed
- Service sparepart stock is decremented/restored through database triggers on service_spareparts insert/delete.
- Business payment rows are mirrored into the financial ledger by a trigger; a unique payment reference is used to prevent duplicate ledger rows.
- Business payment triggers recalculate the associated service/project payment status after payment changes.
- Supplier payments are mirrored to expense ledger entries by a trigger.
- Supplier purchase item inserts increase sparepart stock and update purchase total; the later RPC migration locks the purchase row and validates posted status.
- Supplier payment RPC locks the purchase, calculates paid total, and rejects payments exceeding purchase total.
- Live catalog privileges, trigger behavior under failure/concurrency, and cancellation/reversal flows remain unverified.

## P0.4 — Service and Software Development workflows
Status: IN PROGRESS

### Service workflow observed
- Service list supports search, work-status/payment-status filters, sorting, pagination, Excel export, PDF invoice/receipt, detail view, edit, and delete.
- Service form captures customer/device/problem, work status, fees/estimate, notes, and sparepart usage.
- Service edit currently updates the service row, deletes existing sparepart links, then re-inserts selected links as separate client requests. Each request can trigger stock restoration/decrement. This sequence is not atomic from the frontend; a failure partway through can leave service data and stock links inconsistent.
- Service deletion similarly deletes sparepart links and service row as separate requests. Failure between requests can leave partial state.
- Work status is directly selectable from the form; the inspected UI does not enforce a transition graph or required checklist/approval gates.
- No explicit device asset identity/history, intake checklist, customer approval, technician assignment, QC, handover confirmation, or warranty workflow was found in the inspected ServicePage flow. These are audit-level gaps, not proof that no related functionality exists anywhere else in the repo.

### Software Development workflow observed
- Project list supports search/status filter, pagination, Excel export, project invoice/receipt, detail view, edit, delete, and RAB management/PDF export.
- RAB save creates/updates the RAB header, deletes existing RAB items, re-inserts the item set, then updates project totals using multiple client requests. The sequence is not atomic; partial failure can leave header/items/project totals out of sync.
- Project work status is directly selectable; no explicit lifecycle transition enforcement or approval gates were observed in the inspected form.
- Payment history is shared with Service and tied to source type/source ID.
- No dedicated requirements, scope approval, change request, delivery acceptance, deployment, or post-delivery warranty workflow was observed in the inspected SoftwarePage flow.

### Shared payment history observations
- `PaymentHistory` records amount, date, method, and optional notes; displays paid and remaining totals; allows authorized UI roles to add/delete payment records.
- The UI hides add-payment controls once remaining balance is zero and validates positive amount, but database-side overpayment enforcement and role enforcement need verification.
- Deleting a business payment also deletes its linked cash-ledger row through the trigger relationship; this is destructive financial history rather than a reversal/audit event.
- The UI's role check is not a security boundary; RLS must enforce actual permissions.

## P0.5 — Finance, procurement, and inventory
Status: IN PROGRESS

### Finance
- Finance page lists income/expense ledger entries and calculates totals for the selected period.
- Manual transactions can be created, edited, and deleted; rows linked to business payments are presented as source-managed and cannot be edited/deleted from the Finance page.
- The ledger combines manual entries with payment-trigger-generated entries.
- Broad authenticated RLS policies on financial_transactions remain a high-priority authorization risk pending live verification.

### Procurement
- Procurement page uses `create_supplier_purchase` and `record_supplier_payment` RPCs, and reads `supplier_purchase_balances`.
- Purchase creation supports supplier, date, cash/credit terms, sparepart line items, quantities, and unit costs.
- Supplier payments are separately recorded; the UI surfaces total purchase, paid amount, and outstanding payable.
- Purchase creation and initial cash payment are separate RPC calls in the frontend. If the purchase succeeds and initial payment fails, the purchase remains recorded and the UI reports the partial outcome.
- No void/cancel/reversal workflow is exposed in the inspected ProcurementPage.

### Inventory
- Sparepart page supports item CRUD, low-stock alerts, manual stock adjustment, and search/category filtering.
- Stock adjustment UI captures an optional reason, but the inspected handler only updates the `spareparts.stock` value; it does not persist the reason or create a stock movement/audit record.
- Sparepart form allows direct editing of stock and purchase price, which can bypass procurement movement history.
- Procurement item receipt increases stock through a database trigger. Service sparepart usage decreases stock through insert triggers and deletion restores it.
- A unified stock movement ledger (opening balance, procurement receipt, service consumption, adjustment, return, void/reversal) was not observed in the inspected files.

## Cross-cutting risks and candidate design direction
- Move multi-step service/RAB/procurement operations into transactional database functions or another server-side transaction boundary.
- Establish role/permission matrix at database level; UI role checks should only shape UX.
- Preserve immutable financial and stock histories using reversal/void entries instead of deleting posted records.
- Introduce a stock movement ledger as the auditable source for stock changes, with current stock maintained transactionally.
- Add explicit workflow state transitions and required evidence/approvals where appropriate.
- Separate source inspection findings from live Supabase/runtime verification; no production data or secrets were accessed.

## Audit limitations
- Findings are based on GitHub source and migration files on `update-system`.
- No live Supabase SQL catalog, production data, browser session, build, or end-to-end test has been inspected.
- No application code or database migration has been changed as part of this audit.


## P0.3 — Additional role and inventory findings
- The initial migration's own header comment says profile role is protected, but the actual `profiles_update_own` policy only restricts the row by `auth.uid() = id`; no column-level restriction or role-protection trigger is present in that migration. This is a confirmed source-level mismatch, while exploitability still depends on table grants and any later/live controls.
- `AuthContext` reads `id, full_name, role, phone, created_at` from the current user's profile and derives UI flags from that profile role. These client-side flags do not replace database authorization.
- The service stock decrement trigger subtracts `NEW.quantity` from stock without checking that sufficient stock exists or raising an exception for a negative resulting balance. The form disables choosing zero-stock items, but this is only a UI constraint. A database-side invariant is required.
- Core service and software project RLS policies are role-specific (admin/technician for service; admin/developer for software). Proposal writes are admin-only. This is a useful baseline to preserve while tightening finance/procurement policies.
- Service/project delete triggers delete associated business payments; the payment-to-ledger foreign key cascades to the linked financial transaction. This means deleting a source record can erase its payment and cash-ledger history.

## P0.6 — Initial feature gap and risk register
Status: IN PROGRESS

| Priority | Risk / gap | Source evidence | Recommended direction |
|---|---|---|---|
| P0 / Critical | Profile role self-update may be possible if grants permit | `profiles_update_own` policy has no role-column protection in inspected migration | Restrict profile updates to safe columns; admin-only role assignment through controlled server/database function; verify live grants |
| P0 / Critical | Finance and procurement RLS is broad | Authenticated all-row policies on ledger and procurement tables | Define role/permission matrix and replace broad policies; verify RPC EXECUTE grants |
| P0 / Critical | Stock can become negative | Stock decrement trigger has no quantity/availability guard | Enforce positive quantity and sufficient stock inside transaction/trigger; concurrency-safe row locking |
| P1 / High | Financial history can be erased by deletes | Payment delete and source delete cascades remove linked ledger entries | Introduce void/reversal entries and immutable posted records |
| P1 / High | Multi-step writes can partially succeed | Service sparepart replacement, RAB save, proposal item save, purchase + initial payment use multiple requests | Move workflows into transactional RPCs with validation and clear error handling |
| P1 / High | Stock adjustments lack movement audit | Stock modal updates stock value only; reason is not persisted | Stock movement ledger and adjustment reason/actor/time |
| P1 / High | Manual stock edits bypass movement source | Sparepart form directly updates stock | Separate stock metadata editing from stock quantity movements |
| P1 / High | Workflow gates are weak or absent | Direct work-status selection in Service/Software forms | Explicit state transitions, approvals, checklists, QC and handover |
| P2 / Medium | Domain/data access coupled to page UI | Page components issue Supabase requests directly | Add domain service layer with shared validation and transaction boundaries |
| P2 / Medium | No automated test script observed | package.json scripts lack test command | Add unit/integration coverage around permissions, payments, stock and workflow |

### Preliminary sequencing implications
1. Resolve authorization and stock integrity before adding operational features.
2. Establish immutable financial and inventory movement histories before expanding reporting.
3. Make service, RAB, proposal and procurement writes transactional.
4. Add workflow gates and customer-facing capabilities only after the underlying records are reliable.
5. Keep endpoint/UEM monitoring as a later integration phase, not a prerequisite for stabilizing the current service and maintenance operations platform.



## P0.4 / P0.5 — Source audit completion notes

The inspected frontend and migration scope is sufficient to close the source-review portions of P0.4 and P0.5. This is not a claim that production behavior has been tested.

Additional source-level observations:
- Proposal editing updates the proposal row, deletes all existing proposal items, and inserts the replacement items through separate browser requests. A failure can leave a proposal with missing or incomplete line items.
- The supplier procurement RPC migration improves atomicity for purchase header and item creation and locks the purchase row while recording supplier payments. However, the frontend records an initial cash payment in a separate RPC call after purchase creation, so the overall cash-purchase workflow can still partially complete.
- The supplier purchase item trigger locks the parent purchase row and rejects non-posted purchases. The supplier payment RPC rejects overpayment based on the locked purchase row and current payment total. These controls are useful foundations to preserve.
- The procurement schema still permits broad authenticated table writes at the RLS-policy layer. SECURITY DEFINER functions need explicit caller authorization and carefully scoped EXECUTE privileges; actual effective privileges cannot be concluded from migration source alone.
- Business payment insertion creates a linked income ledger row, and supplier payment insertion creates a linked expense ledger row. Current cascade/delete behavior remains incompatible with immutable posted financial history.

## P0.6 — Risk analysis completion (source scope)

Status: PASSED (SOURCE)

The initial risk register is prioritized by dependency:
1. Authorization and stock integrity are blocking controls.
2. Financial and inventory movement history must be made auditable before expanding reports.
3. Multi-step writes must become atomic before operational workflows grow.
4. Service and customer-facing workflows follow only after the records and permissions are reliable.
5. Contract maintenance and endpoint/UEM integration are later layers.

Production risk severity still depends on live grants, policies, data, and runtime behavior. Do not interpret source-level risks as proof of a successful exploit or confirmed production incident.

## P0.7 — Implementation blueprint

Status: DRAFT FOR REVIEW

See [IMPLEMENTATION-BLUEPRINT.md](IMPLEMENTATION-BLUEPRINT.md). It proposes:
- preserving the current React/Vite/JavaScript/Supabase stack;
- a security and data-safety gate before feature development;
- transactional database operations for service, RAB, proposal, procurement, payment, and stock workflows;
- append-only financial and stock movement histories;
- phased service operations, customer experience, maintenance contracts, reporting, and later UEM integration;
- additive migration, backup, reconciliation, testing, and rollback safeguards.

No application code or database migration has been changed. Phase 1A must not begin until live Supabase state and backup/restore readiness have been reviewed.
