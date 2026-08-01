REQUEST_CHANGES — The plan contradicts locked CH-004/FR-6 behavior, omits required route and contract coverage, and contains non-working deployment and Bugatti assertions.

1. **blocker** — `Design Decisions 1` and the `SNAPSHOT_MAX_AGE_HOURS` snippet: the proposed default is `24`, while CH-004 locks the threshold at 12 hours. The plan's 12-hour summary and 13-hour tests therefore do not verify the proposed implementation.

2. **blocker** — `Design Decision 1` (`TEMPO_SNAPSHOT_MAX_AGE_HOURS`): the master plan explicitly locks out config, environment, and DB plumbing. The proposed operational override violates that locked scope.

3. **blocker** — `Design Decision 5` and the `should_serve_local` match: changing the missing-row arm to `None => false` violates the master plan's requirement that `None => !local_is_empty` remain byte-unchanged.

4. **blocker** — `Design Decision 3`: the plan declares an exactly-12-hour-old snapshot fresh, but the locked CH-004 ambiguity rule resolves toward the live path. The stated boundary behavior is the opposite of the required fail-safe direction.

5. **blocker** — `Design Decision 2` and `Proposed Code Changes`: the helpers take separate internal `Utc::now()` reads, and the unchanged call sites invoke the decision helper again after `selector_source`. FR-6 requires one caller-captured clock read shared by the serving decision and its label; “back-to-back” timing is not that structural guarantee.

6. **blocker** — `Production Deploy Safety`: stacking ancestry and a shared image tag do not satisfy the binding 0006 production gate. Production deployment is manual, schedule application occurs on a later worker schedule pass, and the 0006 report requires evidence that the 6-hour schedule is live and that one 6-hour cycle completed before this behavior reaches production.

7. **major** — `Design Decisions 1 and 3` versus `Test Plan`: the plan is internally inconsistent about both the threshold (24 in code versus 12 elsewhere) and the exact boundary (fresh at 12 hours versus live-path ambiguity). The reviewable implementation contract is not singular.

8. **major** — `selector_source` proposed match and `Discovery Summary`: every non-failed snapshot, including a `running` first-sync row, is labeled `stale` and the existing `degraded` arm is retired. The context pack defines `running` as `degraded`, and the existing fallback labels are an exact repository contract.

9. **major** — `FALLBACK_REASON_STALE` and `expected_files`: the new label is not accounted for in `TRACKED_FALLBACK_REASONS`, `SelectorFallbackReason`, the exact observability snapshot, or the documented dashboard, alert, and runbook label sets. Unknown reasons are dropped by both the metrics path and log exporter, so the proposed tracing/observability claim is false and the file list is incomplete.

10. **major** — `Test Plan` (“The settings suite needs no stale test”): FR-5 explicitly requires stale coverage at both decision sites. The proposed onboarding-only integration test does not cover `list_settings_team_suggestions`, which has its own integration suite and seed helper.

11. **major** — `list_settings_team_suggestions` scope and `Test Plan`: settings can return a cached suggestion list before reading snapshot state or invoking either helper. With a 20-minute cache, a list produced while fresh can still be served after the snapshot becomes stale, so the proposed read-time check does not cover all settings requests.

12. **major** — `Discovery Summary` and the slow-path command for `manager-invites-collaborators.test.toml`: the context pack says that suite never touches snapshot state and has no stale-fallback assertion. It cannot provide the claimed existing manager-surface stale coverage.

13. **major** — `Bugatti — stale detour`, seed probe: the plan seeds `org_users.membership_source = 'github'`, but the local selector serves only `membership_source = 'user_orgs'`. The fresh-control assertion that the probe appears cannot pass with the specified seed.

14. **major** — `Bugatti — stale detour`, backdate SQL: the plan filters `external_slug = 'tempohq-tset'`, while the authoritative org and mock use `tempohq-test`. The update therefore does not target the stated snapshot row.

15. **major** — `Bugatti — stale detour`, stale assertion: the plan expects live GitHub to return `tempo-test-contributor`, but the complete mock response contains only `tempo-test-owner` and `tempo-test-maintainer`; the contributor is a local outside collaborator. The expected live result is false.

16. **major** — `Test Plan` and `Proposed Code Changes`: existing completed-status unit tests construct `completed_at: None` and assert local serving. The proposed `None`-means-stale logic makes those unchanged tests fail, contrary to “existing unit tests unchanged and stay green.”

17. **major** — `Bugatti — stale detour` and `expected_files`: materially expanding the selected-member suite requires the `agent-tests/README.md` inventory row to change in the same seam under the documented testing rule. That required process artifact is omitted.

18. **major** — front matter `merge_strategy`: it names parent SHA `8b31f0d72`, while the authoritative 0006 SHA is `8b31f07d2`. The Discovery Summary and Dependencies use the latter, leaving the branch/stack declaration internally inconsistent.

19. **minor** — `Identified Risks` cadence row: `agent choice` is not one of the canonical risk decision levels (`Agent may decide`, `Agent must check instructions`, or `Agent must confirm with user`).
