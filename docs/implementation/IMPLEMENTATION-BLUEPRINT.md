# Phase 0.7 — Implementation Blueprint

Status: DRAFT FOR REVIEW
Target branch: `update-system`
Scope: planning only. This document does not authorize schema or application changes.

## 1. Executive decision

Stabilize the existing application and its Supabase data model before adding new operational modules. Preserve the current React + Vite + JavaScript + Supabase stack for the first implementation cycle. Do not rewrite the application, introduce a new backend, or migrate databases merely to improve structure.

The current product already has useful working foundations: customers, service jobs, software projects, proposals, payment history, financial transactions, sparepart inventory, and supplier procurement. The implementation should strengthen these foundations incrementally and retain existing records.

## 2. Architectural boundaries

### Keep
- React 18, Vite, JavaScript, React Router, Supabase Auth and Postgres.
- Existing service, software development, proposal, finance, procurement, and sparepart screens while their workflows are incrementally upgraded.
- Existing role vocabulary: `admin`, `technician`, `developer`, until a reviewed permission matrix justifies a change.

### Introduce incrementally
- A domain/data-access layer under `src` so pages do not own multi-step database workflows. Suggested domains: `services`, `software-projects`, `proposals`, `payments`, `finance`, `inventory`, `procurement`, `customers`.
- Database RPCs for operations that must be atomic. A single Postgres function call is the transaction boundary; avoid sequences of independent browser requests for one business operation.
- Explicit database permission policies and server-side validation. Client role flags are UX only.
- Append-only history for posted financial and stock movements. Corrections should use void/reversal records rather than deleting posted history.

Do not build a generic framework or over-abstract simple reads. Extract a domain operation when it centralizes validation, authorization, or transaction behavior.

## 3. Target data concepts

Add only when the corresponding phase is ready; do not create every table in one migration.

| Concept | Purpose | Key design rule |
|---|---|---|
| `stock_movements` | Audit every stock increase/decrease | Record movement type, sparepart, signed quantity, source reference, actor, timestamp, reason; stock update and movement insert happen atomically |
| `financial_reversals` or reversal-linked ledger entries | Correct posted cash movements | Never silently erase a posted payment or its ledger entry |
| `customer_devices` | Stable identity and history of a customer's physical device | Keep device identity separate from each service job; allow incomplete legacy device details |
| `service_status_history` | Trace service lifecycle changes | Record old/new status, actor, timestamp, optional note |
| `service_approvals` | Record customer approval of diagnosis/estimate | Store decision, approved amount/scope, channel/evidence reference, timestamp |
| `service_attachments` | Intake, diagnosis, before/after, QC and handover evidence | Store metadata and private object-storage paths; authorize access |
| `service_warranties` | Warranty terms linked to completed service | Start/end dates, coverage, exclusions, source service |

Existing `spareparts.stock` may remain as the fast current-balance projection initially, but every stock mutation must be performed through a transaction that also records its movement. Do not backfill invented historical movements. If old movement origins cannot be proven, establish a clearly labelled opening-balance snapshot at the migration cutover and retain legacy data as historical context.

## 4. Security and integrity remediation gate

This is the first implementation priority and a blocker for new operational features.

1. Take and verify a recoverable database backup; record migration state and current row counts before changes.
2. Inspect the live Supabase catalog: table grants, RLS enabled state and policies, function owners/security mode, EXECUTE privileges, triggers, constraints, and deployed migration state.
3. Protect `profiles.role`: users may update only approved profile fields. Role assignment must be an admin-authorized database operation; do not rely on hiding a UI field.
4. Replace broad authenticated write policies on `financial_transactions` and supplier procurement tables with a reviewed role/operation matrix.
5. Review every SECURITY DEFINER function. Use a safe search path, validate caller role inside the function, restrict EXECUTE privileges, and avoid trusting caller-supplied actor IDs.
6. Enforce stock availability in the database under row lock. Reject insufficient stock and invalid quantities; ensure concurrent requests cannot produce negative stock.
7. Review overpayment and source ownership checks for business payments. Decide whether payment entry is admin-only or may be delegated to a defined operational role.
8. Prevent hard deletion of posted financial/procurement history. Introduce void/reversal behavior with reason, actor, timestamp, and linked original record.
9. Add automated SQL/integration tests for unauthorized role changes, unauthorized ledger/procurement writes, negative stock, concurrent stock consumption, overpayment, and reversal behavior.

Do not apply security migrations until the live policy/grant snapshot and backup are reviewed. Existing broad policies may overlap with new policies because Postgres permissive policies combine with OR; remediation must remove or replace the old policies, not merely add stricter ones.

## 5. Transaction boundaries

Implement each workflow as one atomic database operation after input contracts are agreed:

- Service save/update with sparepart replacement: update service and reconcile old/new sparepart usage in one transaction.
- RAB save: save header, replace line items, and update project total together.
- Proposal save: save proposal and line items together.
- Supplier purchase: create header and all items together; when cash terms require an initial payment, record that payment in the same transaction or expose a clearly modelled unpaid state. Do not leave ambiguous partial outcomes.
- Business payment: validate source, amount, remaining balance and role; insert payment and ledger effect atomically.
- Stock adjustment: require reason and actor; create movement and update balance together.

RPC functions should return stable identifiers and explicit outcomes. Validation errors should be actionable and should not expose secrets or internal SQL details.

## 6. Delivery phases and dependencies

### Phase 1A — Data safety and authorization
- Live database inventory, backup/restore verification, permission matrix.
- Role/profile protection and RLS/RPC hardening.
- Stock invariant and database-side validation.
- Automated security/integrity tests.

Exit criteria: unauthorized operations fail at the database boundary; stock cannot go negative under concurrent operations; backup/restore procedure is demonstrated; test suite passes.

### Phase 1B — Ledger and atomic operations
- Stock movement ledger and controlled opening-balance cutover.
- Financial reversal/void model.
- Atomic service sparepart, RAB, proposal, procurement, and payment operations.
- Reconciliation reports comparing current stock, movement totals, business payments, and finance ledger.

Exit criteria: each stock or cash change has a traceable source; posted history is not silently deleted; multi-step operations either fully commit or fully roll back; reconciliation has no unexplained variance.

### Phase 1C — Service operations
- Device registry and service intake.
- Intake checklist, diagnosis, estimate and customer approval.
- Technician assignment and controlled service status transitions.
- Before/after evidence, QC, handover, warranty.
- Service history per customer device.

Exit criteria: one service can be traced from intake through handover; approvals and status changes are attributable; sparepart usage reconciles with stock movements.

### Phase 2 — Customer experience
- Customer timeline and communication history.
- Secure customer portal and service status.
- Invoice/receipt access and notifications.
- Follow-up workflow.

Exit criteria: customers can access only their own authorized records and documents.

### Phase 3 — IT maintenance contracts
- Contract and package registry.
- Managed device registry, preventive schedule and visit reports.
- Incident tickets, renewal reminders, recurring billing and maintenance history.

Exit criteria: contract entitlements, devices, incidents, visits, and recurring charges are traceable.

### Phase 4 — Reporting and UEM integration
- Profit/job, sparepart costs, turnaround, technician and recurring-revenue reporting.
- Later, Windows endpoint agent and telemetry ingestion, alert correlation, ticket generation, and maintenance reporting.

UEM is intentionally downstream of reliable customer/device/service/contract records. Do not make endpoint monitoring a prerequisite for stabilizing the current business system.

## 7. Migration and rollout safety

For every schema change:
1. Inspect production schema and data shape first; never assume migration history equals live schema.
2. Prefer additive nullable columns/tables and backward-compatible functions.
3. Deploy database changes before frontend code that depends on them.
4. Backfill only deterministic mappings. Ambiguous customer names or device identities require manual review; do not auto-merge.
5. Validate row counts, totals, foreign-key coverage, and reconciliation queries before enabling new writes.
6. Keep a rollback plan. For destructive or irreversible transformations, use a forward-fix strategy and verified backup rather than assuming a down migration can restore business data.
7. Roll out behind a controlled feature flag or admin-only workflow where practical.
8. Remove legacy write paths only after the new path is verified in production.

## 8. Testing strategy

- Unit tests: input validation, totals, status transitions, permission mapping.
- Database integration tests: RLS, RPC authorization, transactions, stock concurrency, payment limits, reversal rules, trigger behavior.
- UI tests: critical service, payment, procurement and proposal journeys.
- Regression tests: existing invoice/receipt output, exports, historical payment totals, existing service/project records.
- Release checks: lint, production build, automated tests, migration review, and post-deploy smoke tests.

The repository currently has no test script in the inspected package manifest. Select a test runner and database test strategy during Phase 1A; do not claim test coverage until tests exist and run.

## 9. Open decisions before implementation

These require product-owner confirmation or live-system evidence:
- Actual production grants, RLS policies, RPC EXECUTE privileges, and migration state.
- Which roles may create business payments, supplier purchases, stock adjustments, and void/reversal requests.
- Whether technician and developer users may see all customers and financial summaries, or only assigned/operational data.
- How legacy stock balances will be established at cutover and reconciled with physical stock.
- Whether customer portal authentication will use Supabase Auth or a separate customer identity model.
- Retention and access rules for device photos, customer documents, and diagnostic evidence.

## 10. Approval boundary

This blueprint is a proposed implementation sequence, not permission to alter production data. Phase 1A begins only after the live database state, backup/restore readiness, and permission matrix are reviewed. No application code or database migration is included in Phase 0.7.
