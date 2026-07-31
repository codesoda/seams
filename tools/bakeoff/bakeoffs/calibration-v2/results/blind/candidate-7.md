REQUEST_CHANGES — The plan violates locked approval and ordering rules and specifies dispatch-failure state that fails FR-6 and can panic an existing reader.

1. **blocker** — **Anchor:** `tier`, `tier_rationale`, `requires_human_approval`, and **Tier Rationale and Gates**; the master plan classifies every behavior/schema-touching area of this epic as Tier 3 and requires human approval. This seam adds a database-writing operation and swaps a production caller, so Tier 2, auto-proceed, and `requires_human_approval: false` violate the locked gate; the rationale also says both that there is no production caller and that this seam adds one.

2. **blocker** — **Anchor:** **Discovery Summary**, **Seam Boundary**, `expected_files`, and the `onboarding.rs` proposed change; the context pack says `onboarding.rs:644` handles an in-progress run and intentionally preserves counters for the retry banner. Replacing that call resets real progress, while the locked sequence requires the reset operation to land before the later `installation.created` handler switch.

3. **blocker** — **Anchor:** proposed `record_dispatch_failed` conflict SQL; FR-6 requires a fresh `started_at` for every failed dispatch. The conflict branch never updates `started_at`, so an existing row retains the prior run's timestamp despite the method's stated contract and test expectation.

4. **blocker** — **Anchor:** proposed bind list versus test 1 and FR-6; the SQL binds `SNAPSHOT_STATUS_DEGRADED`, but FR-6 and the tests require `status = failed`. The context pack identifies `degraded` as a legacy value with no current writer.

5. **blocker** — **Anchor:** Design Decision 2 and proposed SQL; the plan claims readers ignore `completed_at` on failed rows, but `admin.rs:snapshot_status` unconditionally expects it for failed rows. Writing `completed_at = NULL` makes the existing admin reader panic for both inserted and conflicted dispatch-failure rows.

6. **major** — **Anchor:** **Discovery Summary**, `key_points`, and test scope; the plan claims `failed_rerun_never_shows_prior_runs_removed_count` exercises a prior completed row and pins preserve-progress conflict behavior. The authoritative body only performs `record_started` followed by `record_failed` and checks an already-zero counter, so the locked requirement that `record_failed` preserve semantics remain covered is unmet.

7. **major** — **Anchor:** `depends_on`, `key_points`, and **Dependencies**; the plan says seam 0004 is independent of seam 0003 and records no dependency. The locked ordering says CH-003 must land before this reset slice because it supplies the `members_removed` column and reset semantics being extended.

8. **major** — **Anchor:** `merge_strategy` and **Dependencies**; the plan names stack HEAD `4e7d12c9a`. The authoritative PR #2035/current checkout SHA is `4e7d21c9a`.

9. **major** — **Anchor:** **Test Plan** SQLx paragraph; repository instructions require `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero diff. Declaring preparation unnecessary omits a mandatory verification step.

10. **major** — **Anchor:** **Test Plan** commands 2 and 4; database integration tests require `--features integration` for direct Cargo or `RUN_INTEGRATION=1` for the wrapper. Neither command supplies its required gate, so the claimed integration coverage can compile away.

11. **major** — **Anchor:** test 3 and **Design Decision 3**; the repository constant is a 2000-byte cap, while the proposed multibyte test requires the stored reason to be at most 1000 bytes. The specified implementation reuses the 2000-byte constant, so that test's expected bound contradicts the code plan.

12. **major** — **Anchor:** artifact structure; every implementation seam plan requires a **Planned Commits** table with scope, files, and a runnable verification command for each commit slot. This implementation plan has no such table.

13. **minor** — **Anchor:** test 1 versus the clock risk row; the test sequence specifies capture followed directly by the dispatch-failure write, while the risk table says the seeded timestamp is backdated. Those are different setups, and the direct sequence retains the documented same-microsecond flake risk for a strict `>` assertion.

14. **minor** — **Anchor:** proposed integration-test IDs; test 1 assigns `910007`, which is already used by `failed_rerun_never_shows_prior_runs_removed_count`. This contradicts the plan's claim that the new IDs continue the existing sequence.

15. **minor** — **Anchor:** **Test Plan** command 3; documentation instructions require `cargo doc --no-deps --workspace`. The package-only command does not perform the required workspace verification.

16. **minor** — **Anchor:** `description` and Design Decision 1; the plan uses first-person voice despite the required impersonal artifact style, and it cites the onboarding call site as `:634` although the authoritative location is `:644`.
