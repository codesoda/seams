REQUEST_CHANGES — The plan violates locked FR-5/FR-6 behavior, omits required second-site coverage, and relies on invalid test and deployment evidence.

1. **blocker — Design Decisions 1 / Proposed Code Changes; the master plan locks a 12-hour named constant and explicitly forbids config or env plumbing:** The proposed default is `SNAPSHOT_MAX_AGE_HOURS = 24`, so it would serve snapshots for 12 hours beyond the locked cutoff, and `TEMPO_SNAPSHOT_MAX_AGE_HOURS` independently violates locked scope.

2. **blocker — Design Decision 2 and unchanged call sites; FR-6 requires one caller-captured clock read shared by the served-path decision and its labels:** `selector_source` and the later direct `should_serve_local` call can evaluate different times, so a request crossing the threshold can emit a local label while serving live results or vice versa.

3. **blocker — Production Deploy Safety; seam 0006's report requires production schedule activation and one completed 6-hour cycle, with evidence recorded before merge:** Stacked ancestry only includes the cadence code; it does not prove that the manually dispatched production deploy, Temporal schedule application, or required cycle occurred, contrary to the claim that no merge gate or deploy evidence is needed.

4. **major — Design Decision 5 / `should_serve_local`; FR-5 locks the legacy `None => !local_is_empty` branch byte-unchanged:** Changing the missing-row result to `false` alters behavior expressly excluded from this seam.

5. **major — Design Decision 3 and Unit Test Plan; FR-5 resolves threshold ambiguity toward the live path:** The proposed `<= 12h` freshness rule serves local data at exactly 12 hours, and the listed 11-hour/13-hour cases do not test the exact boundary despite the claim that boundary tests pin it.

6. **major — Integration Test Plan and `expected_files`; FR-5 requires stale coverage at both onboarding and settings decision sites:** The plan explicitly omits a stale settings test even though the settings suite has no live-fallback test of any kind, so the second required site remains unverified.

7. **major — Proposed `selector_source` match; the existing `degraded` reason identifies running first-sync rows and is tracked as expected-transient:** `status != failed` labels every non-failed fallback as `stale`, including running rows, erasing the established degraded signal and misclassifying operational telemetry.

8. **major — Discovery Summary and Unit Test Plan; existing completed-status tests construct rows with `completed_at: None`:** Under the plan's own `completed_at = None => stale` rule, both tests stop serving local and cannot remain green unchanged as claimed.

9. **major — Bugatti stale detour step 1; the local selector only serves `membership_source = 'user_orgs'`:** The probe is seeded with `membership_source = 'github'`, so the fresh-control assertion cannot prove local serving and should not find the probe.

10. **major — Discovery Summary and Slow-path Test Plan; `manager-invites-collaborators.test.toml` never touches snapshot state or asserts suggestions:** Calling it existing stale coverage is contradicted by the suite record, so its run supplies no stale-fallback regression evidence.

11. **major — Bugatti plan and `expected_files`; `docs/web/testing.md:66-70` requires the `agent-tests/README.md` inventory row to change with a material suite expansion:** The proposed stale detour materially expands `selected-member-invite-lifecycle.test.toml`, but the README obligation is absent.

12. **major — `merge_strategy` and Dependencies branch-cut instruction; seam 0006 HEAD is `8b31f07d2`:** Both branch-base instructions use the different SHA `8b31f0d72`, conflicting with the authoritative HEAD and with the correct SHA stated elsewhere in the plan.

13. **minor — Identified Risks decision-level column; canonical values are exactly `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`:** The cadence row uses the noncanonical value `agent choice`.

14. **minor — Identified Risks stale-detour cleanup status; the stated risk is failure before restore:** A later explicit restore step does not run after an aborting intermediate assertion, so the plan's own sequence does not substantiate the claim that this risk is addressed.
