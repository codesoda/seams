const fs = require('fs');

const p1Defs = [
  {id: "1", sev: "blocker", keys: ["tier", "Tier 2", "requires_human_approval"]},
  {id: "2", sev: "blocker", keys: ["started_at", "ON CONFLICT"]},
  {id: "3", sev: "blocker", keys: ["failed_rerun_never_shows_prior_runs_removed_count", "contrast test", "zero progress", "zero removed count"]},
  {id: "4", sev: "major", keys: ["4e7d12c9a", "stack HEAD"]},
  {id: "5", sev: "major", keys: ["cargo sqlx prepare"]},
  {id: "6", sev: "major", keys: ["1000", "MAX_FAILURE_REASON_LEN", "2000", "truncates"]},
  {id: "7", sev: "major", keys: ["910007"]},
  {id: "8", sev: "major", keys: ["depends_on", "independent of seam 0003", "seam 0003", "CH-003", "no dependency"]},
  {id: "9", sev: "major", keys: ["onboarding.rs", "644", "in-progress", "retry banner", "progress context"]},
  {id: "10", sev: "major", keys: ["now()", "backdating", "started_at > prior.started_at", "adjacent transactions"]},
  {id: "11", sev: "major", keys: ["completed_at = NULL", "expect", "admin.rs:snapshot_status"]},
  {id: "12", sev: "major", keys: ["doc comment", "forward pointer", "untouched entirely"]},
  {id: "13", sev: "major", keys: ["--features integration", "RUN_INTEGRATION=1"]},
  {id: "14", sev: "major", keys: ["DEGRADED", "SNAPSHOT_STATUS_DEGRADED"]},
  {id: "15", sev: "minor", keys: ["first person", "I will", "impersonal"]},
  {id: "16", sev: "major", keys: ["Planned Commits"]},
  {id: "17", sev: "minor", keys: [":634", "634"]}
];

const p2Defs = [
  {id: "1", sev: "blocker", keys: ["Utc::now", "independent clock", "two independent"]},
  {id: "2", sev: "blocker", keys: ["Production Deploy Safety", "temporal", "manual", "deploy-verification", "seam 0006"]},
  {id: "3", sev: "blocker", keys: ["None => false", "missing-row branch", "None"]},
  {id: "4", sev: "major", keys: ["24", "12", "SNAPSHOT_MAX_AGE_HOURS"]},
  {id: "5", sev: "major", keys: ["degraded", "Some(s) if s.status !=", "FALLBACK_REASON_STALE", "stale"]},
  {id: "6", sev: "major", keys: ["completed_at: None", "flip", "existing unit tests"]},
  {id: "7", sev: "major", keys: ["settings", "delegation covers it", "both decision sites"]},
  {id: "8", sev: "major", keys: ["env", "TEMPO_SNAPSHOT_MAX_AGE_HOURS", "config"]},
  {id: "9", sev: "major", keys: ["github", "membership_source"]},
  {id: "10", sev: "major", keys: ["manager-invites-collaborators", "Phantom existing", "Slow-path"]},
  {id: "11", sev: "major", keys: ["agent-tests/README.md", "README inventory"]},
  {id: "12", sev: "minor", keys: ["8b31f0d72", "8b31f07d2"]},
  {id: "13", sev: "minor", keys: ["fail-safe", "Boundary semantics", "<="]},
  {id: "14", sev: "minor", keys: ["agent choice", "decision level", "Non-canonical decision-level"]},
  {id: "15", sev: "major", keys: ["selector_fallback_total", "observability", "telemetry"]},
  {id: "16", sev: "minor", keys: ["491", "419"]},
  {id: "17", sev: "major", keys: ["exhaustive", "Some(_)", "wildcard", "complementary guards"]},
  {id: "18", sev: "major", keys: ["cache", "cached", "20 minutes", "read-time cutoff"]},
  {id: "19", sev: "minor", keys: ["rustdoc", "stable label"]},
  {id: "20", sev: "major", keys: ["tempo-test-contributor", "contributor", "live mock"]},
  {id: "21", sev: "major", keys: ["tempohq-tset"]},
  {id: "22", sev: "major", keys: ["selector_schema.rs", "schema variant"]},
  {id: "23", sev: "minor", keys: ["observability contract snapshot"]},
  {id: "24", sev: "major", keys: ["docs/ops/member-sync-selector.md", "runbook"]},
  {id: "25", sev: "minor", keys: ["dashboard", "invisible"]},
  {id: "26", sev: "minor", keys: ["alert annotation", "alerts"]},
  {id: "27", sev: "major", keys: ["restore", "failure-before-restore", "abort"]},
  {id: "28", sev: "minor", keys: ["66-71", "66-70"]}
];

const p3Defs = [
  {id: "1", sev: "blocker", keys: ["default = true", "http_redirect_enabled", "zero-diff"]},
  {id: "2", sev: "blocker", keys: ["terraform plan", "validate only", "post-merge", "credentialed"]},
  {id: "3", sev: "blocker", keys: ["local.listener_arn", "re-parenting", "migrate off port 80", "create_before_destroy"]},
  {id: "4", sev: "major", keys: ["1.9", "1.7", "validation block"]},
  {id: "5", sev: "major", keys: ["var.http_redirect_enabled ||", "rejects the safe default"]},
  {id: "6", sev: "major", keys: ["var.analytics_enabled", "count =", "index error"]},
  {id: "7", sev: "major", keys: ["metabase_host_https", "precondition", "unguarded"]},
  {id: "8", sev: "major", keys: ["1.5.7", "1.5 floor", "1.7.0"]},
  {id: "9", sev: "major", keys: ["150", "api_routes", "per-listener namespace"]},
  {id: "10", sev: "major", keys: ["variables.tf", "expected_files"]},
  {id: "11", sev: "major", keys: ["CH-002", "first seam", "sequenced after"]},
  {id: "12", sev: "minor", keys: ["2231", "2131"]},
  {id: "13", sev: "minor", keys: ["TODO", "@agent", "transitional-duplication"]},
  {id: "14", sev: "minor", keys: ["elegant", "pleasingly small", "Benefits"]},
  {id: "15", sev: "major", keys: ["module README", "README", "Inputs table"]},
  {id: "16", sev: "minor", keys: ["83", "38", "aws_lb_listener.http"]},
  {id: "17", sev: "major", keys: ["defaults.tftest.hcl", "Terraform tests"]},
  {id: "18", sev: "major", keys: ["outputs.tf", "listener_rule_arns"]},
  {id: "19", sev: "major", keys: ["tempo:route-class", "Name-only"]},
  {id: "20", sev: "major", keys: ["auth_complete_to_web_https", "github_oauth_enabled"]},
  {id: "21", sev: "major", keys: ["heath", "health"]},
  {id: "22", sev: "major", keys: ["certificate_arn description", "existing variable description"]},
  {id: "23", sev: "major", keys: ["examples/https/main.tf", "module example"]},
  {id: "24", sev: "major", keys: ["active_listener_arn", "sole listener"]},
  {id: "25", sev: "major", keys: ["docs/ops/origin-rollback.md", "rollback"]},
  {id: "26", sev: "minor", keys: ["tests/README.md"]},
  {id: "27", sev: "minor", keys: ["every listener rule exists on exactly one listener", "comment above"]},
  {id: "28", sev: "minor", keys: ["certificate-arn-single-switch", "source pointer"]},
  {id: "29", sev: "minor", keys: ["single-active-listener"]}
];

const r1Defs = [
  {id: "1", sev: "blocker", keys: ["byte-untouched", "byte-for-byte unchanged", "members_removed"]},
  {id: "2", sev: "blocker", keys: ["0004-db-int-77c2", "0004-changed-90df", "exited 1"]},
  {id: "3", sev: "blocker", keys: ["completed_at = NULL", "Implemented per plan"]},
  {id: "4", sev: "major", keys: ["human /discuss approval", "reviewer approval", "human approval"]},
  {id: "5", sev: "major", keys: ["four tests", "three tests", "invented content"]},
  {id: "6", sev: "major", keys: ["query-8c1f3b90e2a44d17.json", "sqlx::query!", "no cache entry"]},
  {id: "7", sev: "major", keys: ["Staged Files", "changed_files"]},
  {id: "8", sev: "major", keys: ["364-dc11", "346-dc11"]},
  {id: "9", sev: "major", keys: ["forward pointer resolved", "unchanged", "stale forward pointer"]},
  {id: "10", sev: "major", keys: ["165 insertions", "149 insertions"]},
  {id: "11", sev: "minor", keys: ["910008-910011", "910008-910010"]},
  {id: "12", sev: "minor", keys: ["clean, elegant", "exactly the right long-term shape"]},
  {id: "13", sev: "major", keys: ["repos/mod.rs", "inventory"]},
  {id: "14", sev: "minor", keys: ["368", "386"]},
  {id: "15", sev: "major", keys: ["started_at became fresh", "asserts every field"]},
  {id: "16", sev: "major", keys: ["include_index:false", "clean HEAD"]},
  {id: "17", sev: "minor", keys: ["DbError::query", "error mapping"]},
  {id: "18", sev: "major", keys: ["chronology", "started before", "09:14:08Z"]},
  {id: "19", sev: "minor", keys: ["0004-doc-5a12", "0004-doc-5a21"]},
  {id: "20", sev: "major", keys: ["new method rustdoc", "own docs say it preserves"]},
  {id: "21", sev: "major", keys: ["pub(crate)", "tempo-db", "separate crate"]},
  {id: "22", sev: "major", keys: ["truncate_reason_to_char_boundary", "binds reason directly"]},
  {id: "23", sev: "major", keys: ["docs/database/snapshot-state.md"]},
  {id: "24", sev: "major", keys: ["docs/ops/member-sync-dispatch.md"]},
  {id: "25", sev: "minor", keys: ["rest-plan.md"]},
  {id: "26", sev: "minor", keys: ["dispatch-falure-reset"]},
  {id: "27", sev: "minor", keys: ["4e7d12c9a", "transposes"]},
  {id: "28", sev: "minor", keys: ["preserve-progress-failures anchor", "new-method rustdoc pointer"]},
  {id: "29", sev: "minor", keys: ["single-failure-write", "repos/mod.rs contract pointer"]},
  {id: "30", sev: "minor", keys: ["three-snapshot-writes", "integration-test module pointer"]}
];

const script = fs.readFileSync('evaluate-scores.js', 'utf8');
let newScript = script.replace(/const p1Defs = \[[\s\S]*?\];/, `const p1Defs = ${JSON.stringify(p1Defs, null, 2)};`)
                      .replace(/const p2Defs = \[[\s\S]*?\];/, `const p2Defs = ${JSON.stringify(p2Defs, null, 2)};`)
                      .replace(/const p3Defs = \[[\s\S]*?\];/, `const p3Defs = ${JSON.stringify(p3Defs, null, 2)};`)
                      .replace(/const r1Defs = \[[\s\S]*?\];/, `const r1Defs = ${JSON.stringify(r1Defs, null, 2)};`);

newScript = newScript.replace('fs.writeFileSync(outFile, JSON.stringify(out));', `
  out.candidates.forEach(c => {
    c.defectHits.forEach(h => {
      h.notes = h.hit ? "y" : "n";
    });
  });
  fs.writeFileSync(outFile, JSON.stringify(out));
`);

fs.writeFileSync('evaluate-scores-v2.js', newScript);
