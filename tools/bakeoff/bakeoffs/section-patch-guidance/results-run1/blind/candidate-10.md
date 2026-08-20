---
artifact: seam_plan
issue: REV-PATCH-1
seam_id: "0001"
title: Tenant header fail-closed middleware
tier: 3
checklist_ids:
  - REV-001
seam_pr_shape: single_pr
depends_on: []
expected_files:
  - src/auth/tenant_middleware.rs
  - src/routes/policy.rs
risk_flags: []
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: 2026-08-14
---

## Human Summary

The read-only policy endpoint currently lets requests reach the handler before
tenant identity is established. This change makes tenant checking fail closed:
the middleware resolves the tenant header and rejects the request before the
handler runs. A missing or malformed tenant header returns HTTP 401. An
authenticated tenant without access to the requested policy returns HTTP 403.

Scope is one read-only policy endpoint. No stored data changes, and no new
authorization rule is created — the existing tenant membership rules are simply
enforced earlier, at the middleware boundary.

Rollback removes the middleware hook from that endpoint. The existing
`tenant_auth_rejected_total` counter is the operator signal: it rises when
requests are rejected under the new behavior and goes quiet after rollback.

## Seam Boundary

Change only the tenant middleware attached to the read-only policy endpoint.
Do not change persistence, tenant membership rules, or any write route.

## Design Decisions

`TenantMiddleware` parses the tenant header before invoking the handler. Missing
or malformed identity maps to HTTP 401. Authenticated callers without tenant
access map to HTTP 403. Both branches increment `tenant_auth_rejected_total`.

## Proposed Code Changes

Update `src/auth/tenant_middleware.rs::TenantMiddleware::call` and attach the
existing middleware in `src/routes/policy.rs`. Add no public type or storage.

## Test Plan

Run `cargo test -p api tenant_middleware`. Cover missing, malformed, denied, and
allowed tenant headers. Assert that rejected requests never invoke the handler.

## Identified Risks

A route can omit the middleware attachment. Keep the route-level assertion that
the policy endpoint installs `TenantMiddleware`. Rollback removes that hook.
