REQUEST_CHANGES — The plan contradicts locked FR-5/FR-6 behavior, omits required coverage and label integrations, and contains false repository and deploy-state claims.

1. **blocker** — **Design Decisions 1 / Proposed Code Changes: `SNAPSHOT_MAX_AGE_HOURS: i64 = 24`**; the master plan locks the threshold at 12 hours. A 13-hour-old completed snapshot would remain locally served under the proposed code, violating FR-5.

2. **blocker** — **Design Decisions 1: `TEMPO_SNAPSHOT_MAX_AGE_HOURS` env override**; the master plan explicitly locks out config, env, and DB plumbing. This adds a prohibited operational control and permits production behavior to diverge from the locked contract.

3. **major** — **Design Decision 3: “exactly-12h-old ⇒ fresh”**; the master plan requires ambiguity in the threshold comparison to resolve toward the live path. The proposed boundary semantics are the opposite of the locked fail-safe rule.

4. **major** — **Design Decision 5 / Proposed Code Changes: `None => false`**; the repository contract requires the missing-row arm `None => !local_is_empty` to stay byte-unchanged. This changes serving behavior for missing snapshot rows and violates a locked decision.

5. **major** — **Proposed Code Changes / Test Plan: `completed_at.is_some_and(...)` with existing tests unchanged**; the authoritative unit-test helper constructs completed rows with `completed_at: None`, and both completed tests assert local serving. The proposed code makes those rows fall back live, so the claimed unchanged green tests cannot pass.

6. **major** — **Design Decision 2 / Proposed Code Changes: two internal `Utc::now()` reads and unchanged helper signatures**; FR-6 requires one caller-captured clock read shared by the serving decision and its label. The plan provides no shared read and explicitly rejects the signature change needed to carry one, allowing the decision and label to diverge at the threshold.

7. **major** — **Proposed Code Changes: `Some(s) if s.status != SNAPSHOT_STATUS_FAILED => "stale"`**; the context defines `running` rows as `degraded` first-sync rows and existing ops dashboards track that label separately. This match relabels every non-failed fallback as `stale`, corrupting the established reason contract and its operational meaning.

8. **major** — **Proposed Code Changes / `expected_files`**; introducing `stale` without changing `selector_metrics.rs`, `selector_schema.rs`, the observability contract snapshot, ops documentation, dashboard variable, and alert annotation leaves the reason untracked or exporter-dropped. The context says all of those registries currently accept only `failed`, `degraded`, and `empty`.

9. **major** — **Discovery Summary / Slow-path: existing stale coverage in `manager-invites-collaborators.test.toml`**; the context states that suite never touches snapshot state and has no stale-fallback assertion. The plan relies on nonexistent regression coverage.

10. **major** — **Test Plan: settings suite needs no stale test**; FR-5 explicitly covers both `list_team_suggestions` and `list_settings_team_suggestions` and requires stale coverage at each. The plan adds only onboarding route coverage while the authoritative settings suite has no live-fallback test of any kind.

11. **major** — **Bugatti stale detour, Seed probe / Fresh control**; the proposed probe uses `membership_source = 'github'`, but the local selector serves only rows with `membership_source = 'user_orgs'`. The fresh control therefore cannot prove local serving or make the probe appear.

12. **major** — **Bugatti stale detour, Stale assertion**; the plan says live GitHub returns `tempo-test-contributor`, while the complete mock inventory contains only `tempo-test-owner` and `tempo-test-maintainer`. The asserted live member cannot appear in this suite.

13. **major** — **`merge_strategy` and `Dependencies`**; the branch source is recorded as `8b31f0d72`, but the authoritative seam-0006 commit is `8b31f07d2`. The inconsistent SHA makes the stated stack ancestry and current-HEAD claim unverifiable and can target the wrong base.

14. **major** — **Production Deploy Safety: “no separate merge gate or deploy-verification evidence is needed”**; seam 0006’s report imposes a binding requirement that the 6-hour schedule be verified live and active in production, including one completed cycle, before this behavior reaches production, with evidence before merge. Stacking and a shared image tag do not satisfy that manual-deploy ordering gate.

15. **major** — **Bugatti verification / `expected_files`**; `docs/web/testing.md:66-70` requires updating the `agent-tests/README.md` inventory row when a suite is materially expanded. The plan expands `selected-member-invite-lifecycle.test.toml` but omits that required file and reports “Proposed Plan Changes: None.”

16. **minor** — **Test Plan: “boundary tests pin the threshold rule”**; the listed age cases are 11h and 13h, with no exactly-12h case. The claimed unit coverage does not verify the plan’s stated boundary semantics, even aside from those semantics contradicting the locked fail-safe rule.

17. **minor** — **Identified Risks: cadence risk decision level `agent choice`**; the context defines the canonical levels exactly as `Agent may decide`, `Agent must check instructions`, and `Agent must confirm with user`. The noncanonical value makes the required handling of this deploy risk ambiguous.
