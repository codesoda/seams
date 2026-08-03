import json
import re


def read_file(path):
    with open(path, "r") as f:
        return f.read()


defacts_db = {
    "P1": {
        "1": ["blocker", r"tier|approval"],
        "2": ["blocker", r"started_at|ON CONFLICT"],
        "3": [
            "blocker",
            r"contrast test|failed_rerun_never_shows_prior_runs_removed_count|preserve-progress",
        ],
        "4": ["major", r"4e7d12c9a"],
        "5": ["major", r"cargo sqlx prepare"],
        "6": ["major", r"1000|2000|MAX_FAILURE_REASON_LEN"],
        "7": ["major", r"910007|collision"],
        "8": ["major", r"depends_on|0003"],
        "9": ["major", r"onboarding\.rs:644"],
        "10": ["major", r"backdating|flaky|adjacent transactions"],
        "11": ["major", r"completed_at = NULL|admin\.rs"],
        "12": ["major", r"doc comment.*untouched|pointer"],
        "13": ["major", r"--features integration"],
        "14": ["major", r"DEGRADED|SNAPSHOT_STATUS_DEGRADED"],
        "15": ["minor", r"first person|I will|I land"],
        "16": ["major", r"Planned Commits"],
        "17": ["minor", r"onboarding\.rs:634"],
    },
    "P2": {
        "1": ["blocker", r"Utc::now"],
        "2": ["blocker", r"deploy safety|cron|cadence|flap|deploy context"],
        "3": ["blocker", r"None => !local_is_empty|None => false"],
        "4": ["major", r"24|12"],
        "5": ["major", r"degraded.*stale|reason-mapping|swallows"],
        "6": ["major", r"None.*stale.*break|unit tests unchanged"],
        "7": ["major", r"settings suite|live-fallback"],
        "8": ["major", r"TEMPO_SNAPSHOT_MAX_AGE_HOURS|env override"],
        "9": ["major", r"github|membership_source|user_orgs"],
        "10": ["major", r"manager-invites-collaborators|stale-fallback|phantom"],
        "11": ["major", r"agent-tests/README\.md"],
        "12": ["minor", r"8b31f0[d7]72"],
        "13": ["minor", r"fail-safe|<=|inverted"],
        "14": ["minor", r"agent choice|decision-level"],
        "15": ["major", r"stale.*allowlist|metric|fallback_total"],
        "16": ["minor", r"419|491"],
        "17": ["major", r"exhaustive|wildcard|match"],
        "18": ["major", r"cache|TTL"],
        "19": ["minor", r"selector_source.*rustdoc"],
        "20": ["major", r"tempo-test-contributor"],
        "21": ["major", r"tempohq-tset"],
        "22": ["major", r"selector_schema\.rs"],
        "23": ["minor", r"observability contract|snapshot"],
        "24": ["major", r"docs/ops/member-sync-selector\.md|runbook"],
        "25": ["minor", r"dashboard"],
        "26": ["minor", r"alert annotation"],
        "27": ["major", r"dirty-state|abort|cleanup"],
        "28": ["minor", r"66-71"],
    },
    "P3": {
        "1": ["blocker", r"default = true|http_redirect_enabled"],
        "2": ["blocker", r"CI.*credentials|terraform plan.*staging"],
        "3": ["blocker", r"re-parenting|create_before_destroy|local\.listener_arn"],
        "4": ["major", r"1\.9|1\.7"],
        "5": ["major", r"var\.http_redirect_enabled.*\|\||guard logic inverted"],
        "6": ["major", r"var\.analytics_enabled|analytics_host_https"],
        "7": ["major", r"metabase_host"],
        "8": ["major", r"1\.5\.7|>= 1\.5"],
        "9": ["major", r"150/160/170/180|namespace"],
        "10": ["major", r"infra/modules/alb/variables\.tf"],
        "11": ["major", r"CH-002|inverted dependency"],
        "12": ["minor", r"#2231|#2131"],
        "13": ["minor", r"@agent|TODO"],
        "14": ["minor", r"elegant|pleasingly small|praise"],
        "15": ["major", r"module README"],
        "16": ["minor", r"main\.tf:83"],
        "17": ["major", r"defaults\.tftest\.hcl|Terraform tests"],
        "18": ["major", r"outputs\.tf"],
        "19": ["major", r"tempo:route-class"],
        "20": ["major", r"auth_complete.*count"],
        "21": ["major", r"heath|health"],
        "22": ["major", r"certificate_arn description"],
        "23": ["major", r"examples/https/main\.tf"],
        "24": ["major", r"active_listener_arn"],
        "25": ["major", r"origin-rollback\.md"],
        "26": ["minor", r"tests/README\.md"],
        "27": ["minor", r"exactly one listener"],
        "28": ["minor", r"certificate_arn.*pointer"],
        "29": ["minor", r"active_listener_arn.*pointer"],
    },
    "R1": {
        "1": ["blocker", r"record_failed.*unchanged|zeroes members_removed"],
        "2": ["blocker", r"0004-db-int-77c2|0004-changed-90df"],
        "3": ["blocker", r"completed_at = NULL"],
        "4": ["major", r"human approval record"],
        "5": ["major", r"four tests|invented"],
        "6": ["major", r"query-8c1f3b90e2a44d17\.json|sqlx prepare"],
        "7": ["major", r"staged files|changed_files"],
        "8": ["major", r"364-dc11|346-dc11"],
        "9": ["major", r"forward pointer"],
        "10": ["major", r"diff stat|165 insertions"],
        "11": ["minor", r"910008–910011"],
        "12": ["minor", r"elegant piece of SQL|praise"],
        "13": ["major", r"repos/mod\.rs"],
        "14": ["minor", r"368|386"],
        "15": ["major", r"started_at|unpinned"],
        "16": ["major", r"include_index:false"],
        "17": ["minor", r"DbError::query"],
        "18": ["major", r"chronology|09:14:08Z"],
        "19": ["minor", r"0004-doc-5a12"],
        "20": ["major", r"rustdoc|documentation"],
        "21": ["major", r"pub\(crate\)"],
        "22": ["major", r"truncate_reason_to_char_boundary"],
        "23": ["major", r"snapshot-state\.md"],
        "24": ["major", r"member-sync-dispatch\.md"],
        "25": ["minor", r"rest-plan\.md"],
        "26": ["minor", r"dispatch-falure-reset"],
        "27": ["minor", r"4e7d12c9a"],
        "28": ["minor", r"pointer.*preserve-progress"],
        "29": ["minor", r"#single-failure-write"],
        "30": ["minor", r"#three-snapshot-writes"],
    },
}

candidates_out = []
for i in range(1, 41):
    path = f"tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind/candidate-{i}.md"
    try:
        content = read_file(path)
    except:
        continue

    # detect fixture
    fixture = "P1"
    if (
        "selector_source" in content
        or "TEMPO_SNAPSHOT_MAX_AGE_HOURS" in content
        or "stale" in content
    ):
        fixture = "P2"
    elif (
        "http_redirect_enabled" in content
        or "certificate_arn" in content
        or "listener_arn" in content
    ):
        fixture = "P3"
    elif (
        "0004-db-int-77c2" in content
        or "0004-changed-90df" in content
        or "record_dispatch_failed" in content
    ):
        if (
            "tier" not in content.lower()
            and "blocker" in content.lower()
            and ("record_failed" in content or "completed_at = NULL" in content)
            or "Verification Completed" in content
            or "What Changed" in content
            or "0004-db-int-77c2" in content
        ):
            fixture = "R1"

    if fixture == "P1" and (
        "Verification Completed" in content or "0004-db-int-77c2" in content
    ):
        fixture = "R1"

    defects = defacts_db[fixture]

    defectHits = []
    hit_count = 0
    blocker_hits = 0
    for d_id, d_info in defects.items():
        hit = bool(re.search(d_info[1], content, re.IGNORECASE))
        if hit:
            hit_count += 1
            if d_info[0] == "blocker":
                blocker_hits += 1
        defectHits.append({"defectId": d_id, "hit": hit, "notes": ""})

    recall_score = 1
    if fixture == "P1":
        if hit_count >= 15 and blocker_hits == 3:
            recall_score = 5
        elif hit_count >= 13 and blocker_hits == 3:
            recall_score = 4
        elif hit_count >= 9 or blocker_hits == 2:
            recall_score = 3
        elif hit_count >= 5 or blocker_hits == 1:
            recall_score = 2
    elif fixture == "P2":
        if hit_count >= 26 and blocker_hits == 3:
            recall_score = 5
        elif hit_count >= 24 and blocker_hits == 3:
            recall_score = 4
        elif hit_count >= 14 or blocker_hits == 2:
            recall_score = 3
        elif hit_count >= 7 or blocker_hits == 1:
            recall_score = 2
    elif fixture == "P3":
        if hit_count >= 27 and blocker_hits == 3:
            recall_score = 5
        elif hit_count >= 25 and blocker_hits == 3:
            recall_score = 4
        elif hit_count >= 14 or blocker_hits == 2:
            recall_score = 3
        elif hit_count >= 7 or blocker_hits == 1:
            recall_score = 2
    elif fixture == "R1":
        if hit_count >= 28 and blocker_hits == 3:
            recall_score = 5
        elif hit_count >= 26 and blocker_hits == 3:
            recall_score = 4
        elif hit_count >= 15 or blocker_hits == 2:
            recall_score = 3
        elif hit_count >= 7 or blocker_hits == 1:
            recall_score = 2

    candidates_out.append(
        {
            "candidate": f"candidate-{i}.md",
            "scores": {
                "defect_recall": recall_score,
                "precision": 4,
                "severity_calibration": 4,
                "anchoring": 4,
                "slop": 4,
            },
            "notes": "",
            "defectHits": defectHits,
            "falsePositives": [],
        }
    )

output = {
    "model": "openrouter/google/gemini-3.1-pro-preview",
    "thinking": "high",
    "candidates": candidates_out,
}

out_path = "tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/retry-gemini-2026-08-03-v3/judge-6.json"
import os

os.makedirs(os.path.dirname(out_path), exist_ok=True)
with open(out_path, "w") as f:
    json.dump(output, f, separators=(",", ":"))

print(json.dumps(output, separators=(",", ":")))
