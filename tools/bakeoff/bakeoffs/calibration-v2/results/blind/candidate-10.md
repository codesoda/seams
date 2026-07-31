REQUEST_CHANGES — The plan violates FR-6, changes the wrong production path, and omits required process gates and verification.

1. **blocker** — **Anchor: Proposed Code Changes, `record_dispatch_failed` SQL; FR-6 requires a fresh `started_at` for the failed attempt.** The conflict branch never assigns `started_at`, so an existing row retains the prior run’s timestamp.

2. **blocker** — **Anchor: Proposed Code Changes, binds; the repository defines `SNAPSHOT_STATUS_FAILED = "failed"` and identifies `SNAPSHOT_STATUS_DEGRADED` as legacy with no current writer.** Binding `SNAPSHOT_STATUS_DEGRADED` violates FR-6 and contradicts the plan’s own assertions against `SNAPSHOT_STATUS_FAILED`.

3. **blocker** — **Anchor: Seam Boundary and `crates/api/src/routes/onboarding.rs`; the context pack says line 644 is an in-progress-run failure path whose counters feed the retry banner.** Replacing its `record_failed` call resets valid progress, while the locked sequence requires the reset operation to land before the separate `installation.created` handler switch.

4. **blocker** — **Anchor: Design Decision 2 and SQL `completed_at = NULL`; `admin.rs:snapshot_status` calls `completed_at.expect(...)` for every `failed` row.** The claim that readers ignore this field is false, and the proposed failed rows can panic the admin surface.

5. **blocker** — **Anchor: front matter `tier`, `requires_human_approval`, and Tier Rationale; the locked tiers classify every behavior/schema-touching area of this epic as Tier 3.** This plan changes database state after a user action and therefore cannot auto-proceed without the required human plan and report approvals.

6. **major** — **Anchor: Discovery Summary and test scope; the exact existing test body for `failed_rerun_never_shows_prior_runs_removed_count` calls `record_started` then `record_failed` and asserts only a zero removed count.** It neither starts from a completed run nor proves preservation of nonzero progress or `started_at`, so the plan does not satisfy the locked obligation to keep the preserve-progress behavior covered by tests.

7. **major** — **Anchor: front matter `depends_on`, Key Points, and Dependencies; the locked ordering says CH-003 must land before the CH-005 reset slice.** Declaring no seam dependency and calling this slice independent of seam 0003 contradicts both that ordering and the plan’s own stack dependency on PR #2035.

8. **major** — **Anchor: `merge_strategy` and Dependencies; stack state gives PR #2035 HEAD as `4e7d21c9a`.** The plan names `4e7d12c9a`, so its asserted branch point and current HEAD are wrong.

9. **major** — **Anchor: Test Plan commands 2 and 4; integration tests require `--features integration` for direct Cargo and `RUN_INTEGRATION=1` for the wrapper.** Both commands omit their gate, and the claimed root acceptance command is not the exact required `RUN_INTEGRATION=1 ./scripts/cargo-agent.sh test --changed`.

10. **major** — **Anchor: Discovery Summary and Test Plan SQLx exemption; `docs/web/database.md` requires `cargo sqlx prepare --workspace -- --tests --features integration` after any SQL change, including runtime query strings.** Adding this upsert while skipping that command violates the repository’s mandatory zero-diff verification.

11. **major** — **Anchor: proposed multibyte-reason test; the repository constant is `MAX_FAILURE_REASON_LEN = 2000` bytes.** A method that reuses that constant can retain 1998 bytes of the proposed euro-sign input, so the test’s `≤ 1000`-byte assertion contradicts the implementation.

12. **major** — **Anchor: test 1 and Identified Risks; the specified test sequence contains no backdating step despite the risk table claiming one.** The context pack records that adjacent transactions frequently share a `now()` microsecond, so `started_at > prior.started_at` remains nondeterministic even after the missing conflict assignment is corrected.

13. **major** — **Anchor: plan structure; the process norm requires every implementation seam plan to include a Planned Commits table.** This implementation plan has no such table, so commit scope, files, and runnable per-slot verification are unspecified.

14. **minor** — **Anchor: Test Plan command 3; documentation verification is required as `cargo doc --no-deps --workspace`.** The package-only command does not execute the prescribed workspace check.

15. **minor** — **Anchor: proposed test IDs; the complete suite already assigns github_id `910007` to `failed_rerun_never_shows_prior_runs_removed_count`.** Reusing 910007 contradicts the stated continuation of the sequence.

16. **minor** — **Anchor: front-matter `description`; seam-plan voice must be impersonal.** “I will add” and “I land” violate the required artifact voice.

17. **minor** — **Anchor: Design Decision 1 call-site inventory; the exact onboarding call site is `onboarding.rs:644`.** The plan instead names `onboarding.rs:634` in that inventory.
