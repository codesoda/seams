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

Retry transient database failures three times. Return the existing worker error
when retries are exhausted. Validation failures do not retry.

## Proposed Code Changes

Update `src/worker/retry.rs::run_with_retry`. Keep the current public policy API
and typed error surface.

## Test Plan

Run the policy retry suite and confirm eventual success and exhausted retries.

## Identified Risks

Excess retries increase request latency. Keep the loop bounded and do not retry
validation failures.
