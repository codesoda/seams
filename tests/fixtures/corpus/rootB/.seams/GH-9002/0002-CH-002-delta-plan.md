---
artifact: seam_plan
issue: GH-9002
seam_id: "0002"
tier: 2
created_at: "2026-08-10"
---

## Human Summary

Synthetic tier-2 plan created after the window used for date tests.

## Design Decisions

Chose the simpler adapter to keep the seam independent.

## Proposed Code Changes

Add `delta()` and a thin wrapper; two call sites updated.

## Test Plan

Two unit tests plus one integration test for the wrapper.
