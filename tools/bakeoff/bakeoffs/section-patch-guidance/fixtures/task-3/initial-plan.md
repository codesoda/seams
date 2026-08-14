---
artifact: seam_plan
issue: REV-PATCH-3
seam_id: "0001"
title: Persistent deployment lease store
tier: 3
checklist_ids:
  - REV-003
seam_pr_shape: single_pr
depends_on: []
expected_files:
  - src/deploy/cache.rs
  - src/deploy/runner.rs
risk_flags: []
requires_human_approval: true
seam_kind: implementation
created_by: seam_planner
created_at: 2026-08-14
---

## Human Summary

The deploy runner uses a process-local cache to prevent duplicate deployment
work. Restarting a runner clears the cache.

## Seam Boundary

Change `src/deploy/cache.rs` and `src/deploy/runner.rs`. Do not add persistence,
migrations, or cross-process coordination.

## Design Decisions

Add `LocalDeployCache` with a 60-second entry. The runner checks the cache before
starting and deletes the entry when work finishes.

## Proposed Code Changes

Create `src/deploy/cache.rs::LocalDeployCache` and call it from
`src/deploy/runner.rs::run_deployment`.

## Test Plan

Run `cargo test -p deploy runner`. Cover a cache hit and cache expiry.

## Identified Risks

Two runner processes can deploy concurrently. Deployment currently uses one
runner process, so this is accepted.
