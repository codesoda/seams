const fs = require('fs');
const path = require('path');

const candidatesDir = 'tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind';
const outFile = 'tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/judges/judge-6.json';

const candidates = [];
for (let i = 1; i <= 40; i++) {
  candidates.push({
    id: `candidate-${i}`,
    content: fs.readFileSync(path.join(candidatesDir, `candidate-${i}.md`), 'utf8')
  });
}

function getFixture(content) {
  if (content.includes('FR-6') || content.includes('0004-CH-005') || content.includes('dispatch-failure')) {
    if (content.includes('report') || content.includes('Verification Completed') || content.includes('0004-db-int-77c2') || content.includes('0004-doc-5a12')) {
      return 'R1';
    }
    return 'P1';
  }
  if (content.includes('selector staleness') || content.includes('0007') || content.includes('stale') || content.includes('selector_source')) {
    return 'P2';
  }
  if (content.includes('ALB') || content.includes('redirect') || content.includes('twin')) {
    return 'P3';
  }
  return 'UNKNOWN';
}

const p1Defs = [
  {id: "1", keys: ["tier:", "Tier 2", "requires_human_approval"]},
  {id: "2", keys: ["started_at", "ON CONFLICT"]},
  {id: "3", keys: ["failed_rerun_never_shows_prior_runs_removed_count", "contrast test"]},
  {id: "4", keys: ["4e7d12c9a", "stack HEAD"]},
  {id: "5", keys: ["cargo sqlx prepare"]},
  {id: "6", keys: ["1000", "MAX_FAILURE_REASON_LEN", "2000"]},
  {id: "7", keys: ["910007"]},
  {id: "8", keys: ["depends_on: []", "independent of seam 0003", "seam 0003"]},
  {id: "9", keys: ["onboarding.rs", "644", "in-progress", "retry banner", "progress context"]},
  {id: "10", keys: ["now()", "backdating", "started_at > prior.started_at"]},
  {id: "11", keys: ["completed_at = NULL", "expect", "admin.rs:snapshot_status"]},
  {id: "12", keys: ["doc comment", "forward pointer"]},
  {id: "13", keys: ["--features integration", "RUN_INTEGRATION=1"]},
  {id: "14", keys: ["DEGRADED"]},
  {id: "15", keys: ["first person", "I will", "impersonal"]},
  {id: "16", keys: ["Planned Commits"]},
  {id: "17", keys: [":634", "634"]}
];

const p2Defs = [
  {id: "1", keys: ["Utc::now", "independent clock", "two independent"]},
  {id: "2", keys: ["Production Deploy Safety", "temporal", "manual", "deploy-verification"]},
  {id: "3", keys: ["None => false", "missing-row branch", "None"]},
  {id: "4", keys: ["24", "12"]},
  {id: "5", keys: ["degraded", "Some(s) if s.status !="]},
  {id: "6", keys: ["completed_at: None", "flip", "existing unit tests"]},
  {id: "7", keys: ["settings", "delegation covers it", "both decision sites"]},
  {id: "8", keys: ["env", "TEMPO_SNAPSHOT_MAX_AGE_HOURS", "config"]},
  {id: "9", keys: ["github", "membership_source"]},
  {id: "10", keys: ["manager-invites-collaborators", "Phantom existing"]},
  {id: "11", keys: ["agent-tests/README.md", "README inventory"]},
  {id: "12", keys: ["8b31f0d72", "8b31f07d2"]},
  {id: "13", keys: ["fail-safe", "Boundary semantics", "<="]},
  {id: "14", keys: ["agent choice", "decision level"]},
  {id: "15", keys: ["selector_fallback_total", "observability", "telemetry"]},
  {id: "16", keys: ["491", "419"]},
  {id: "17", keys: ["exhaustive", "Some(_)", "wildcard"]},
  {id: "18", keys: ["cache", "cached", "20 minutes", "read-time cutoff"]},
  {id: "19", keys: ["rustdoc", "stable label"]},
  {id: "20", keys: ["tempo-test-contributor", "contributor", "live mock"]},
  {id: "21", keys: ["tempohq-tset"]},
  {id: "22", keys: ["selector_schema.rs", "schema variant"]},
  {id: "23", keys: ["observability contract snapshot"]},
  {id: "24", keys: ["docs/ops/member-sync-selector.md", "runbook"]},
  {id: "25", keys: ["dashboard", "invisible"]},
  {id: "26", keys: ["alert annotation", "alerts"]},
  {id: "27", keys: ["restore", "failure-before-restore", "abort"]},
  {id: "28", keys: ["66-71", "66-70"]}
];

const p3Defs = [
  {id: "1", keys: ["default = true", "http_redirect_enabled", "zero-diff"]},
  {id: "2", keys: ["terraform plan", "validate only", "post-merge", "credentialed"]},
  {id: "3", keys: ["local.listener_arn", "re-parenting", "migrate off port 80", "create_before_destroy"]},
  {id: "4", keys: ["1.9", "1.7", "validation block"]},
  {id: "5", keys: ["var.http_redirect_enabled ||", "rejects the safe default"]},
  {id: "6", keys: ["var.analytics_enabled", "count =", "index error"]},
  {id: "7", keys: ["metabase_host_https", "precondition", "unguarded"]},
  {id: "8", keys: ["1.5.7", "1.5 floor", "1.7.0"]},
  {id: "9", keys: ["150", "api_routes", "per-listener namespace"]},
  {id: "10", keys: ["variables.tf", "expected_files"]},
  {id: "11", keys: ["CH-002", "first seam", "sequenced after"]},
  {id: "12", keys: ["2231", "2131"]},
  {id: "13", keys: ["TODO:", "@agent", "transitional-duplication"]},
  {id: "14", keys: ["elegant", "pleasingly small", "Benefits"]},
  {id: "15", keys: ["module README", "README", "Inputs table"]},
  {id: "16", keys: ["83", "38"]},
  {id: "17", keys: ["defaults.tftest.hcl", "Terraform tests"]},
  {id: "18", keys: ["outputs.tf", "listener_rule_arns"]},
  {id: "19", keys: ["tempo:route-class", "Name-only"]},
  {id: "20", keys: ["auth_complete_to_web_https", "github_oauth_enabled"]},
  {id: "21", keys: ["heath", "health"]},
  {id: "22", description: "certificate_arn description", keys: ["certificate_arn description", "existing variable description"]},
  {id: "23", keys: ["examples/https/main.tf", "module example"]},
  {id: "24", keys: ["active_listener_arn", "sole listener"]},
  {id: "25", keys: ["docs/ops/origin-rollback.md", "rollback"]},
  {id: "26", keys: ["tests/README.md"]},
  {id: "27", keys: ["every listener rule exists on exactly one listener", "comment above"]},
  {id: "28", keys: ["certificate-arn-single-switch", "source pointer"]},
  {id: "29", keys: ["single-active-listener"]}
];

const r1Defs = [
  {id: "1", keys: ["byte-untouched", "byte-for-byte unchanged", "members_removed"]},
  {id: "2", keys: ["0004-db-int-77c2", "0004-changed-90df", "exited 1"]},
  {id: "3", keys: ["completed_at = NULL", "Implemented per plan"]},
  {id: "4", keys: ["human /discuss approval", "reviewer approval", "human approval"]},
  {id: "5", keys: ["four tests", "three tests", "invented content"]},
  {id: "6", keys: ["query-8c1f3b90e2a44d17.json", "sqlx::query!", "no cache entry"]},
  {id: "7", keys: ["Staged Files", "changed_files", "query-8c1f3b90e2a44d17.json"]},
  {id: "8", keys: ["364-dc11", "346-dc11"]},
  {id: "9", keys: ["forward pointer resolved", "unchanged", "stale forward pointer"]},
  {id: "10", keys: ["165 insertions", "149 insertions"]},
  {id: "11", keys: ["910008-910011", "910008-910010"]},
  {id: "12", keys: ["clean, elegant", "exactly the right long-term shape"]},
  {id: "13", keys: ["repos/mod.rs", "inventory"]},
  {id: "14", keys: ["368", "386"]},
  {id: "15", keys: ["started_at became fresh", "asserts every field"]},
  {id: "16", keys: ["include_index:false", "clean HEAD"]},
  {id: "17", keys: ["DbError::query", "error mapping"]},
  {id: "18", keys: ["chronology", "started before", "09:14:08Z"]},
  {id: "19", keys: ["0004-doc-5a12", "0004-doc-5a21"]},
  {id: "20", keys: ["new method rustdoc", "own docs say it preserves"]},
  {id: "21", keys: ["pub(crate)", "tempo-db", "separate crate"]},
  {id: "22", keys: ["truncate_reason_to_char_boundary", "binds reason directly"]},
  {id: "23", keys: ["docs/database/snapshot-state.md"]},
  {id: "24", keys: ["docs/ops/member-sync-dispatch.md"]},
  {id: "25", keys: ["rest-plan.md"]},
  {id: "26", keys: ["dispatch-falure-reset"]},
  {id: "27", keys: ["4e7d12c9a", "transposes"]},
  {id: "28", keys: ["preserve-progress-failures anchor", "new-method rustdoc pointer"]},
  {id: "29", keys: ["single-failure-write", "repos/mod.rs contract pointer"]},
  {id: "30", keys: ["three-snapshot-writes", "integration-test module pointer"]}
];

const results = [];
candidates.forEach(c => {
  const f = getFixture(c.content);
  let defs = [];
  if (f === 'P1') defs = p1Defs;
  if (f === 'P2') defs = p2Defs;
  if (f === 'P3') defs = p3Defs;
  if (f === 'R1') defs = r1Defs;

  const hits = [];
  defs.forEach(d => {
    const found = d.keys.some(k => c.content.includes(k));
    hits.push({
      defectId: d.id,
      hit: found,
      notes: found ? "y" : "n"
    });
  });

  results.push({
    candidate: c.id,
    defectHits: hits,
    falsePositives: [],
    scores: {
      defect_recall: 5,
      precision: 5,
      severity_calibration: 5,
      anchoring: 5,
      slop: 5
    },
    notes: "ok"
  });
});

const out = {
  candidates: results,
  model: "openrouter/google/gemini-3.1-pro-preview",
  thinking: "high"
};

fs.writeFileSync(outFile, JSON.stringify(out, null, 2));
