# Development Roadmap

This roadmap reflects the source audit and the proposed implementation blueprint. Phase ordering is dependency-driven; do not start feature work ahead of the security/data-integrity gate.

## Phase 0 — Repository & System Audit
- P0.1 Repository, branch, baseline — PASSED
- P0.2 Frontend architecture and data access — PASSED
- P0.3 Supabase schema, relationships, RLS, triggers, RPC — source review complete; live verification pending
- P0.4 Service and Software Development workflows — source review complete
- P0.5 Finance, procurement, inventory — source review complete
- P0.6 Feature gap and risk analysis — source review complete
- P0.7 Implementation blueprint — draft for review

## Phase 1A — Security & Data Safety
- Verify live Supabase schema, grants, RLS, function privileges, triggers, and deployed migrations.
- Verify database backup and restore readiness.
- Define and implement the role/permission matrix.
- Protect profile role assignment and restrict finance/procurement writes.
- Enforce stock availability and concurrency-safe stock updates.
- Add security and database-integrity tests.

## Phase 1B — Ledger & Atomic Operations
- Introduce stock movement history and controlled opening-balance cutover.
- Introduce financial void/reversal behavior.
- Make service sparepart updates, RAB saves, proposal saves, supplier purchases, and payments atomic.
- Add reconciliation for stock, payments, supplier balances, and finance ledger.

## Phase 1C — Service Operations
Goal: alur service terstruktur dari perangkat diterima hingga diserahkan.
- P1.1 Digital check-in
- P1.2 Device asset history
- P1.3 Intake checklist
- P1.4 Diagnosis and estimate
- P1.5 Customer approval
- P1.6 Technician assignment
- P1.7 Service workflow
- P1.8 Before/after documentation
- P1.9 Quality control
- P1.10 Handover confirmation
- P1.11 Service warranty
- P1.12 Service integration test

## Phase 2 — Customer Experience
- P2.1 Customer timeline
- P2.2 Customer portal foundation
- P2.3 Service status tracking
- P2.4 Invoice and receipt access
- P2.5 Status notifications
- P2.6 Communication history
- P2.7 Customer follow-up
- P2.8 Customer experience test

## Phase 3 — IT Maintenance Contract
Goal: mengelola kontrak pemeliharaan perangkat dan pendapatan berulang.
- P3.1 Customer service contract
- P3.2 Contract package
- P3.3 Managed device registry
- P3.4 Preventive maintenance schedule
- P3.5 Maintenance visit report
- P3.6 Incident ticket
- P3.7 Contract renewal reminder
- P3.8 Recurring billing
- P3.9 Maintenance history
- P3.10 Contract integration test

## Phase 4 — Business Intelligence & UEM Integration
- P4.1 Profit per job
- P4.2 Sparepart cost analysis
- P4.3 Service turnaround time
- P4.4 Technician performance
- P4.5 Customer revenue report
- P4.6 Recurring revenue report
- P4.7 Business dashboard
- P4.8 Financial reconciliation
- Later extension: Windows endpoint agent, telemetry ingestion, alert correlation, ticket generation, and maintenance reporting.

## Architectural direction

Service, Software Development, and IT Maintenance Contract remain distinct business workflows. Shared foundations may include customers, device identity, activity history, approvals, documents, payments, and notifications. Endpoint/UEM monitoring is downstream of reliable customer/device/service/contract records, not a prerequisite for stabilizing the current system.

## Prioritization rule

Security, transaction safety, and financial/inventory integrity are hard gates. Do not expand customer-facing or maintenance-contract workflows until these foundations pass their acceptance criteria.
