#!/usr/bin/env python3
"""Validator for the P0 human reference set.

Implements the completeness checks from
tools/bakeoff/tasks/2026-08-03-p0-human-reference-set.md.

Usage:
  python3 validate_reference.py <reference.json> [--out validation.json]

Exit code 0 = all checks pass, 1 = at least one check failed.
Fixture-local seeded-defect counts come from the frozen answer key:
P1=17, P2=28, P3=29, R1=30 (3 blockers each).
"""

import hashlib
import json
import os
import re
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../../../../.."))
BASE = os.path.join(REPO, "tools/bakeoff/bakeoffs/judge-panel-calibration-p0")
CORPUS_MANIFEST = os.path.join(BASE, "results/corpus/manifest.txt")
RUBRIC = os.path.join(REPO, "tools/bakeoff/rubrics/plan-review.md")
ANSWER_KEY = os.path.join(
    REPO, "tools/bakeoff/bakeoffs/hard-review-fixtures/tasks/answer-key.md"
)
BLIND = os.path.join(BASE, "results/corpus/blind")
REF_MANIFEST = os.path.join(BASE, "results/reference-set/manifest.txt")

EXPECTED_DEFECTS = {"P1": 17, "P2": 28, "P3": 29, "R1": 30}
VALID_SEV = {"blocker", "major", "minor"}
VALID_CONF = {"high", "medium", "low"}
SCORE_KEYS = ("anchoring", "slop", "format_quality")
# Substrings that would indicate model/variant leakage into the reference file.
LEAK_PAT = re.compile(
    r"(gpt|claude|gemini|sonnet|opus|haiku|grok|llama|mistral|qwen|deepseek|o[34]-|variant-|arm-)",
    re.IGNORECASE,
)


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    ref_path = sys.argv[1]
    out_path = None
    if "--out" in sys.argv:
        out_path = sys.argv[sys.argv.index("--out") + 1]

    ref = json.load(open(ref_path))
    checks = []

    def check(name, ok, detail=""):
        checks.append({"check": name, "passed": bool(ok), "detail": detail})

    cands = ref.get("candidates", [])
    ids = [c.get("candidate") for c in cands]

    # 1. exactly 40 unique candidate IDs
    check("exactly_40_candidates", len(cands) == 40, f"found {len(cands)}")
    check(
        "candidate_ids_unique",
        len(set(ids)) == len(ids),
        f"{len(ids) - len(set(ids))} duplicates",
    )
    expected_ids = {f"candidate-{i}" for i in range(1, 41)}
    check(
        "candidate_ids_in_range",
        set(ids) == expected_ids,
        f"unexpected={sorted(set(ids) - expected_ids)} missing={sorted(expected_ids - set(ids))}",
    )

    # 2. per-candidate structure
    bad_defects, bad_fields, bad_scores, bad_fp, bad_sev, bad_conf = (
        [],
        [],
        [],
        [],
        [],
        [],
    )
    for c in cands:
        cid = c.get("candidate")
        fx = c.get("fixture")
        n = EXPECTED_DEFECTS.get(fx)
        if n is None:
            bad_defects.append(f"{cid}: unknown/missing fixture {fx!r}")
        else:
            got = [h.get("defectId") for h in c.get("defectHits", [])]
            if got != [str(i) for i in range(1, n + 1)]:
                bad_defects.append(f"{cid}: expected {n} ids 1..{n}, got {len(got)}")
            if not all(isinstance(x, str) for x in got):
                bad_defects.append(f"{cid}: non-string defectId")
        for k in ("findings", "scores", "uncertainties", "notes"):
            if k not in c:
                bad_fields.append(f"{cid}: missing {k}")
        s = c.get("scores", {})
        for k in SCORE_KEYS:
            v = s.get(k)
            if not isinstance(v, int) or isinstance(v, bool) or not 1 <= v <= 5:
                bad_scores.append(f"{cid}.{k}={v!r}")
        for h in c.get("defectHits", []):
            if not isinstance(h.get("hit"), bool):
                bad_fields.append(f"{cid}/{h.get('defectId')}: hit not bool")
            if h.get("hit"):
                if h.get("severityObserved") not in VALID_SEV:
                    bad_sev.append(
                        f"{cid}/{h.get('defectId')}={h.get('severityObserved')!r}"
                    )
                if not h.get("evidence"):
                    bad_fields.append(
                        f"{cid}/{h.get('defectId')}: hit without evidence"
                    )
            if h.get("confidence") not in VALID_CONF:
                bad_conf.append(f"{cid}/{h.get('defectId')}={h.get('confidence')!r}")
        for fd in c.get("findings", []):
            if fd.get("falsePositive"):
                if not fd.get("evidence"):
                    bad_fp.append(f"{cid}/{fd.get('id')}: FP without evidence")
                if fd.get("severityObserved") not in VALID_SEV:
                    bad_fp.append(
                        f"{cid}/{fd.get('id')}: FP severity {fd.get('severityObserved')!r}"
                    )

    check(
        "every_candidate_has_all_seeded_defects",
        not bad_defects,
        "; ".join(bad_defects[:8]),
    )
    check("required_fields_present", not bad_fields, "; ".join(bad_fields[:8]))
    check("scores_int_1_to_5", not bad_scores, "; ".join(bad_scores[:8]))
    check("hit_severity_values_valid", not bad_sev, "; ".join(bad_sev[:8]))
    check("confidence_values_valid", not bad_conf, "; ".join(bad_conf[:8]))
    check(
        "false_positives_have_evidence_and_severity", not bad_fp, "; ".join(bad_fp[:8])
    )

    # 3. input hashes still match the frozen corpus
    live = {
        "corpusManifestSha256": sha256(CORPUS_MANIFEST),
        "rubricSha256": sha256(RUBRIC),
        "answerKeySha256": sha256(ANSWER_KEY),
    }
    for k, v in live.items():
        check(f"hash_matches_{k}", ref.get(k) == v, f"ref={ref.get(k)} live={v}")

    # blinded artifacts unchanged vs the frozen reference-set manifest
    drift = []
    if os.path.exists(REF_MANIFEST):
        for line in open(REF_MANIFEST):
            line = line.strip()
            if not line or line.startswith("#") or "candidate-" not in line:
                continue
            parts = line.split()
            if len(parts) != 2:
                continue
            want, path = parts
            full = os.path.join(REPO, path)
            if not os.path.exists(full) or sha256(full) != want:
                drift.append(path)
        check(
            "blinded_artifacts_unchanged",
            not drift,
            f"{len(drift)} drifted: {drift[:5]}",
        )
    else:
        check(
            "blinded_artifacts_unchanged", False, "reference-set/manifest.txt not found"
        )

    # 4. no model/variant labels leaked into the reference file
    leaks = sorted(set(LEAK_PAT.findall(json.dumps(ref))))
    check("no_model_or_variant_labels", not leaks, f"matches: {leaks[:8]}")

    # 5. human sign-off (fails for AI drafts by design)
    adj = ref.get("adjudicator", {})
    check(
        "adjudicator_is_human", adj.get("type") == "human", f"type={adj.get('type')!r}"
    )
    check(
        "adjudicator_identified",
        bool(adj.get("nameOrHandle"))
        and "RECORD_APPROVED_HUMAN" not in str(adj.get("nameOrHandle"))
        and "UNSIGNED" not in str(adj.get("nameOrHandle")),
        f"nameOrHandle={adj.get('nameOrHandle')!r}",
    )
    check(
        "completed_at_recorded",
        bool(adj.get("completedAt")),
        f"completedAt={adj.get('completedAt')!r}",
    )
    check(
        "independent_of_judge_outputs", adj.get("independentOfJudgeOutputs") is True, ""
    )

    passed = sum(1 for c in checks if c["passed"])
    result = {
        "validatedFile": os.path.relpath(ref_path, REPO),
        "checksTotal": len(checks),
        "checksPassed": passed,
        "checksFailed": len(checks) - passed,
        "overall": "PASS" if passed == len(checks) else "FAIL",
        "checks": checks,
    }
    if out_path:
        json.dump(result, open(out_path, "w"), indent=2)
    print(
        json.dumps(
            {
                k: result[k]
                for k in (
                    "validatedFile",
                    "checksTotal",
                    "checksPassed",
                    "checksFailed",
                    "overall",
                )
            },
            indent=2,
        )
    )
    for c in checks:
        if not c["passed"]:
            print(f"  FAIL {c['check']}: {c['detail']}")
    return 0 if result["overall"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
