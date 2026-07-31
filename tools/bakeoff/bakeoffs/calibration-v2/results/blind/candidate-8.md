REQUEST_CHANGES — The plan violates locked CH-005 semantics, tier gates, repository contracts, and mandatory verification requirements.

1. **blocker — Proposed Code Changes / repository SQL:** The upsert binds `SNAPSHOT_STATUS_DEGRADED`, while FR-6 requires `status = failed` and the context pack says `degraded` is a legacy value with no current writer. The proposed implementation also contradicts its test assertions against `SNAPSHOT_STATUS_FAILED`.

2. **blocker — Proposed Code Changes / `ON CONFLICT` clause:** The conflict branch never assigns `started_at`, although FR-6 requires a fresh timestamp belonging to the failed attempt. An existing row therefore retains the prior run's timestamp, defeating the seam's core acceptance criterion.

3. **blocker — Design Decisions 2 / `completed_at = NULL`:** The claim that readers ignore `completed_at` on failed rows is contradicted by `admin.rs:snapshot_status`, which calls `expect("terminal snapshot rows carry completed_at")` for `failed`. A correctly failed row produced by this plan would panic on the admin surface.

4. **blocker — Discovery Summary, Seam Boundary, and `onboarding.rs` change:** The plan calls the `onboarding.rs:644` path a never-started dispatch, but the context pack identifies it as a mid-flight failure whose preserved counters drive the retry banner. Switching that caller to reset semantics destroys valid progress and violates the locked requirement that the reset land before the later `installation.created` handler switch.

5. **blocker — Front matter `tier`, `requires_human_approval`, and Tier Rationale:** The locked tier policy makes every behavior/schema-touching epic area Tier 3, and this seam changes database state after an onboarding action. `tier: 2`, `requires_human_approval: false`, and auto-proceed omit both required human approval gates.

6. **blocker — Discovery Summary and Seam Boundary test coverage claim:** The complete existing test body for `failed_rerun_never_shows_prior_runs_removed_count` starts and immediately fails a row, then checks only that an already-zero removed count remains zero; it does not establish preservation of prior progress or `started_at`. Leaving existing tests unmodified fails the locked requirement that `record_failed`'s preserve-progress conflict semantics remain covered.

7. **blocker — Test Plan commands 2 and 4:** The direct integration test command lacks `--features integration`, and the changed-test acceptance command lacks `RUN_INTEGRATION=1`; the context pack says these tests compile away without those gates. The plan therefore does not execute its new tests or the repository's required acceptance gate.

8. **blocker — Test Plan SQLx assertion:** `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after every SQL change, including runtime query strings with an expected zero diff. Declaring SQLx preparation unnecessary omits a mandatory verification step.

9. **major — Front matter `depends_on` and Key Points:** `depends_on: []` and the claim of independence contradict the locked ordering that CH-003 must land before this reset slice. The plan itself relies on CH-003's `members_removed` substrate and stacks on its PR.

10. **major — Front matter `merge_strategy` and Dependencies:** Both sections name stack HEAD `4e7d12c9a`, but the authoritative CH-003 HEAD is `4e7d21c9a`. The plan identifies the wrong base SHA.

11. **major — Proposed test 3:** The expected `≤ 1000`-byte failure reason contradicts `MAX_FAILURE_REASON_LEN = 2000`. Reusing the stated helper and constant on a 3000-byte euro-string produces approximately 2000 bytes, so the proposed test cannot pass.

12. **major — Plan structure:** This implementation seam has no Planned Commits table, although the process format requires one row per commit slot and the absent `commit_slots` field defaults to one. The plan omits the required commit scope, file list, and runnable per-slot verification command.

13. **major — Test Plan command 3:** The required documentation verification is `cargo doc --no-deps --workspace`, not `cargo doc --no-deps -p tempo-db`. The proposed command does not satisfy the documented touched-comment check.

14. **minor — Front matter `description`:** The description uses first-person voice (`I will`), contrary to the required impersonal seam-plan voice.
