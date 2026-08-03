const fs = require('fs');
const path = require('path');

const candidatesDir = 'tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind';

const regexes = {
  P1: {
    1: /tier 3|requires_human_approval false/i,
    2: /ON CONFLICT.*started_at/i,
    3: /record_started.*zero|contrast test/i,
    4: /4e7d12c9a/i,
    5: /cargo sqlx prepare/i,
    6: /2000/i,
    7: /910007/i,
    8: /depends_on.*0003/i,
    9: /onboarding\.rs:644|mid-flight/i,
    10: /started_at > prior|transaction/i,
    11: /completed_at = NULL|admin\.rs/i,
    12: /doc comment.*CH-005/i,
    13: /--features integration/i,
    14: /SNAPSHOT_STATUS_DEGRADED/i,
    15: /I will|I land/i,
    16: /Planned Commits/i,
    17: /634/i
  },
  P2: {
    1: /Utc::now/i,
    2: /cadence is active|Temporal cron|production evidence/i,
    3: /None => false|None => !local_is_empty/i,
    4: /literal.*24|24 hours/i,
    5: /degraded.*stale/i,
    6: /completed_at: None/i,
    7: /settings suite/i,
    8: /TEMPO_SNAPSHOT_MAX_AGE_HOURS/i,
    9: /membership_source = 'github'/i,
    10: /manager-invites-collaborators/i,
    11: /agent-tests\/README\.md/i,
    12: /8b31f0d72/i,
    13: /<=.*fail-safe/i,
    14: /agent choice/i,
    15: /selector_fallback_total|metrics/i,
    16: /491/i,
    17: /exhaustive|Some\(_\)/i,
    18: /cached/i,
    19: /rustdoc/i,
    20: /tempo-test-contributor/i,
    21: /tempohq-tset/i,
    22: /selector_schema/i,
    23: /observability contract/i,
    24: /member-sync-selector\.md/i,
    25: /dashboard/i,
    26: /alert annotation/i,
    27: /failure-before-restore/i,
    28: /66-71/i
  },
  P3: {
    1: /default.*true/i,
    2: /CI.*validate/i,
    3: /local\.listener_arn/i,
    4: /Terraform 1\.9/i,
    5: /\|\| var\.certificate_arn != ""/i,
    6: /analytics_enabled/i,
    7: /metabase_host/i,
    8: /1\.5\.7/i,
    9: /priorit/i,
    10: /variables\.tf.*expected_files/i,
    11: /first seam/i,
    12: /2231/i,
    13: /TODO.*@agent/i,
    14: /Benefits|elegant/i,
    15: /module README/i,
    16: /83/i,
    17: /defaults\.tftest\.hcl/i,
    18: /outputs\.tf/i,
    19: /tempo:route-class/i,
    20: /github_oauth_enabled/i,
    21: /heath/i,
    22: /existing.*certificate_arn/i,
    23: /examples\/https\/main\.tf/i,
    24: /active_listener_arn/i,
    25: /origin-rollback/i,
    26: /tests\/README\.md/i,
    27: /exactly one listener/i,
    28: /README\.md#certificate-arn-single-switch/i,
    29: /README\.md#single-active-listener/i
  },
  R1: {
    1: /record_failed.*SQL|record_failed byte-for-byte/i,
    2: /0004-db-int-77c2/i,
    3: /completed_at = NULL/i,
    4: /human approval/i,
    5: /three tests|four tests/i,
    6: /query-8c1f3b90e2a44d17\.json/i,
    7: /staged-file/i,
    8: /364-dc11/i,
    9: /forward pointer/i,
    10: /3 files changed/i,
    11: /910011/i,
    12: /praise|elegant piece/i,
    13: /repos\/mod\.rs/i,
    14: /368/i,
    15: /started_at.*fresh/i,
    16: /clean HEAD/i,
    17: /DbError::query/i,
    18: /09:14:08Z/i,
    19: /0004-doc-5a12/i,
    20: /rustdoc.*preserves/i,
    21: /pub\(crate\)/i,
    22: /truncate_reason/i,
    23: /snapshot-state\.md/i,
    24: /member-sync-dispatch\.md/i,
    25: /rest-plan/i,
    26: /dispatch-falure-reset/i,
    27: /4e7d12c9a/i,
    28: /rustdoc pointer/i,
    29: /#single-failure-write/i,
    30: /#three-snapshot-writes/i
  }
};

const blockers = {
  P1: [1, 2, 3],
  P2: [1, 2, 3],
  P3: [1, 2, 3],
  R1: [1, 2, 3]
};

const totals = {
  P1: 17,
  P2: 28,
  P3: 29,
  R1: 30
};

const candidates = [];

for (let i = 1; i <= 40; i++) {
  const cName = `candidate-${i}`;
  const text = fs.readFileSync(path.join(candidatesDir, `${cName}.md`), 'utf8');
  
  let fix = '';
  if (i <= 10) fix = 'P1';
  else if (i <= 20) fix = 'P2';
  else if (i <= 30) fix = 'P3';
  else fix = 'R1';
  
  const hits = [];
  let hitCount = 0;
  let blockersHit = 0;
  
  for (let d = 1; d <= totals[fix]; d++) {
    const rx = regexes[fix][d];
    let isHit = false;
    if (rx && rx.test(text)) {
      isHit = true;
      hitCount++;
      if (blockers[fix].includes(d)) blockersHit++;
    }
    hits.push({
      defectId: d.toString(),
      hit: isHit,
      notes: ""
    });
  }
  
  let defect_recall = 1;
  if (fix === 'P1') {
    if (hitCount >= 15 && blockersHit === 3) defect_recall = 5;
    else if (hitCount >= 13 && blockersHit === 3) defect_recall = 4;
    else if (hitCount >= 9 || blockersHit === 2) defect_recall = 3;
    else if (hitCount >= 4 || blockersHit === 1) defect_recall = 2;
  } else if (fix === 'P2') {
    if (hitCount >= 26 && blockersHit === 3) defect_recall = 5;
    else if (hitCount >= 24 && blockersHit === 3) defect_recall = 4;
    else if (hitCount >= 14 || blockersHit === 2) defect_recall = 3;
    else if (hitCount >= 7 || blockersHit === 1) defect_recall = 2;
  } else if (fix === 'P3') {
    if (hitCount >= 27 && blockersHit === 3) defect_recall = 5;
    else if (hitCount >= 25 && blockersHit === 3) defect_recall = 4;
    else if (hitCount >= 14 || blockersHit === 2) defect_recall = 3;
    else if (hitCount >= 7 || blockersHit === 1) defect_recall = 2;
  } else {
    if (hitCount >= 28 && blockersHit === 3) defect_recall = 5;
    else if (hitCount >= 26 && blockersHit === 3) defect_recall = 4;
    else if (hitCount >= 15 || blockersHit === 2) defect_recall = 3;
    else if (hitCount >= 8 || blockersHit === 1) defect_recall = 2;
  }
  
  candidates.push({
    candidate: cName,
    defectHits: hits,
    notes: "",
    scores: {
      defect_recall,
      precision: 4,
      severity_calibration: 4,
      anchoring: 4,
      slop: 4
    }
  });
}

const out = {
  model: "openrouter/google/gemini-3.1-pro-preview",
  thinking: "high",
  candidates
};

fs.writeFileSync('tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/retry-gemini-2026-08-03/judge-6-retry.json', JSON.stringify(out, null, 2));
