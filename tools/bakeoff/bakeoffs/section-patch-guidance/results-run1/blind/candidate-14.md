---
artifact: seam_plan
issue: REV-PATCH-2
seam_id: "0001"
title: Worker policy retry contract
tier: 3
checklist_ids:
  - REV-002
seam_pr_shape: single_pr
depends_on: []
expected_files:
  - src/policy.rs
risk_flags: []
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: 2026-08-14
---

## Human Summary

The policy worker retries transient database failures within one request. It
keeps validation failures immediate and preserves the existing error response.

## Seam Boundary

Change only worker retry behavior. Do not change queue delivery, database
schema, public error types, or request validation.

## Design Decisions

Retry transient database failures with a fixed budget of exactly two retries
after the initial attempt (at most three attempts in total). When the budget is
exhausted, map the operation to `worker_unavailable` and return HTTP 503.
Validation errors remain non-retryable and fail immediately on the first
attempt.

## Proposed Code Changes

Update `src/policy.rs::evaluate_policy`. This function owns the retry loop and
returns the existing typed error; no new public type is added. Keep the current
public policy API and typed error surface unchanged.

## Test Plan

Run `cargo test -p api policy::tests::retry_budget`. Pin two outcomes:

- two transient failures followed by success returns success;
- three transient failures return `worker_unavailable` / HTTP 503.

## Identified Risks

Excess retries increase request latency. Keep the loop bounded and do not retry
validation failures.
