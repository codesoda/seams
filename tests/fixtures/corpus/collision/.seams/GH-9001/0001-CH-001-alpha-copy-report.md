---
artifact: seam_report
issue: GH-9001
seam_id: "0001"
tier: 1
created_at: "2026-08-01"
---

## Human Summary

Synthetic tier-1 plan for the corpus regression suite. All ids are fake.

## Seam Boundary

Adds one function behind an existing interface; no schema change.

## Proposed Code Changes

Add `alpha()` to the fixture module and wire one call site.

## Test Plan

One unit test for `alpha()`; no integration change.
