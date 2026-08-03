#!/usr/bin/env python3
import json
import math
import statistics
from pathlib import Path

ROOT = Path("tools/bakeoff")
ER = ROOT / "bakeoffs/ensemble-review/results"
CRITERIA = ["defect_recall", "precision", "severity_calibration", "anchoring", "slop"]
MAPPING = json.loads((ER / "mapping.json").read_text())
MAP = {m["candidate"]: m for m in MAPPING}


def load(path):
    d = json.loads(Path(path).read_text())
    return d["candidates"] if isinstance(d, dict) else d


def normalize(rows):
    out = {}
    for c in rows:
        n = int(c["candidate"].split("-")[1])
        prefix = "P1" if n <= 10 else "P2" if n <= 20 else "P3" if n <= 30 else "R1"
        x = json.loads(json.dumps(c))
        for h in x["defectHits"]:
            if "-" not in h["defectId"]:
                h["defectId"] = prefix + "-" + h["defectId"]
        out[c["candidate"]] = x
    return out


J1 = normalize(load(ER / "judges/judge-1.json"))
J2 = normalize(load(ER / "judges/judge-2.json"))
J3 = normalize(load(ER / "judges/judge-3-gemini-3.1-pro-preview.json"))
OLD3 = normalize(load(ER / "judges/judge-3-invalid-requested-gemini-actual-sol.json"))

classification = json.loads(
    (
        ROOT
        / "bakeoffs/google-frontier-judge-selection/full/defect-classification.json"
    ).read_text()
)
severity = {d: x["severity"] for d, x in classification.items()}
classes = {d: x["class"] for d, x in classification.items()}
assert len(severity) == 104


def pearson(a, b):
    ma = sum(a) / len(a)
    mb = sum(b) / len(b)
    num = sum((x - ma) * (y - mb) for x, y in zip(a, b))
    da = sum((x - ma) ** 2 for x in a)
    db = sum((y - mb) ** 2 for y in b)
    return None if da == 0 or db == 0 else num / math.sqrt(da * db)


def score_summary(js):
    artifact = {}
    for c in MAP:
        artifact[c] = {
            k: sum(j[c]["scores"][k] for j in js) / len(js) for k in CRITERIA
        }
        artifact[c]["overall"] = sum(artifact[c][k] for k in CRITERIA) / len(CRITERIA)
    by_variant = {}
    for v in ["A", "B"]:
        cs = [c for c, m in MAP.items() if m["variant"] == v]
        by_variant[v] = {}
        for k in CRITERIA + ["overall"]:
            vals = [artifact[c][k] for c in cs]
            by_variant[v][k] = {
                "mean": sum(vals) / len(vals),
                "sd": statistics.stdev(vals),
            }
    diffs = {}
    for k in CRITERIA + ["overall"]:
        vals = []
        for task in ["task-plan-1", "task-plan-2", "task-plan-3", "task-report-1"]:
            for s in range(1, 6):
                a = next(
                    c
                    for c, m in MAP.items()
                    if m["task"] == task and m["sample"] == s and m["variant"] == "A"
                )
                b = next(
                    c
                    for c, m in MAP.items()
                    if m["task"] == task and m["sample"] == s and m["variant"] == "B"
                )
                vals.append(artifact[b][k] - artifact[a][k])
        diffs[k] = {
            "mean": sum(vals) / len(vals),
            "sd": statistics.stdev(vals),
            "bWins": sum(x > 0 for x in vals),
            "ties": sum(x == 0 for x in vals),
            "aWins": sum(x < 0 for x in vals),
        }
    task = {}
    for t in ["task-plan-1", "task-plan-2", "task-plan-3", "task-report-1"]:
        task[t] = {}
        for v in ["A", "B"]:
            cs = [c for c, m in MAP.items() if m["task"] == t and m["variant"] == v]
            task[t][v] = {
                k: sum(artifact[c][k] for c in cs) / len(cs)
                for k in CRITERIA + ["overall"]
            }
    return {
        "artifactScores": artifact,
        "byVariant": by_variant,
        "pairedDiffs": diffs,
        "taskMeans": task,
    }


def hit_summary(js):
    out = {
        "byVariant": {},
        "byTask": {},
        "bySeverity": {},
        "byClass": {},
        "everyDefect": {},
    }
    for v in ["A", "B"]:
        cs = [c for c, m in MAP.items() if m["variant"] == v]
        totals = []
        for j in js:
            totals.append(sum(h["hit"] for c in cs for h in j[c]["defectHits"]))
        majority = sum(
            sum(
                next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                for j in js
            )
            >= 2
            for c in cs
            for d in [h["defectId"] for h in js[0][c]["defectHits"]]
        )
        denom = sum(len(js[0][c]["defectHits"]) for c in cs)
        out["byVariant"][v] = {
            "perJudge": totals,
            "majority": majority,
            "denominator": denom,
            "rate": majority / denom,
        }
    for t in ["task-plan-1", "task-plan-2", "task-plan-3", "task-report-1"]:
        out["byTask"][t] = {}
        for v in ["A", "B"]:
            cs = [c for c, m in MAP.items() if m["task"] == t and m["variant"] == v]
            denom = sum(len(js[0][c]["defectHits"]) for c in cs)
            pj = [sum(h["hit"] for c in cs for h in j[c]["defectHits"]) for j in js]
            maj = sum(
                sum(
                    next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                    for j in js
                )
                >= 2
                for c in cs
                for d in [h["defectId"] for h in js[0][c]["defectHits"]]
            )
            out["byTask"][t][v] = {
                "perJudge": pj,
                "majority": maj,
                "denominator": denom,
                "rate": maj / denom,
            }
    for grouping, name in [(severity, "bySeverity"), (classes, "byClass")]:
        labels = sorted(set(grouping.values()))
        for label in labels:
            out[name][label] = {}
            for v in ["A", "B"]:
                cs = [c for c, m in MAP.items() if m["variant"] == v]
                pairs = [
                    (c, d)
                    for c in cs
                    for d in [h["defectId"] for h in js[0][c]["defectHits"]]
                    if grouping[d] == label
                ]
                pj = [
                    sum(
                        next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                        for c, d in pairs
                    )
                    for j in js
                ]
                maj = sum(
                    sum(
                        next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                        for j in js
                    )
                    >= 2
                    for c, d in pairs
                )
                out[name][label][v] = {
                    "perJudge": pj,
                    "majority": maj,
                    "denominator": len(pairs),
                    "rate": maj / len(pairs),
                }
    for taskprefix in ["P1", "P2", "P3", "R1"]:
        ids = sorted(
            [d for d in severity if d.startswith(taskprefix + "-")],
            key=lambda x: int(x.split("-")[1]),
        )
        for d in ids:
            out["everyDefect"][d] = {}
            for v in ["A", "B"]:
                cs = [
                    c
                    for c, m in MAP.items()
                    if m["variant"] == v
                    and any(h["defectId"] == d for h in js[0][c]["defectHits"])
                ]
                pj = [
                    sum(
                        next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                        for c in cs
                    )
                    for j in js
                ]
                maj = sum(
                    sum(
                        next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                        for j in js
                    )
                    >= 2
                    for c in cs
                )
                out["everyDefect"][d][v] = {
                    "perJudge": pj,
                    "majority": maj,
                    "denominator": len(cs),
                }
    return out


def judge_stats(js, names):
    grand = {
        k: sum(j[c]["scores"][k] for j in js for c in MAP) / (len(js) * len(MAP))
        for k in CRITERIA
    }
    grand["overall"] = sum(grand[k] for k in CRITERIA) / len(CRITERIA)
    offsets = {}
    for name, j in zip(names, js):
        means = {k: sum(j[c]["scores"][k] for c in MAP) / len(MAP) for k in CRITERIA}
        means["overall"] = sum(means[k] for k in CRITERIA) / len(CRITERIA)
        offsets[name] = {
            k: {"mean": means[k], "offset": means[k] - grand[k]}
            for k in CRITERIA + ["overall"]
        }
    corr = {}
    for ai in range(len(js)):
        for bi in range(ai + 1, len(js)):
            a, b = js[ai], js[bi]
            corr[names[ai] + "-" + names[bi]] = {
                "all": pearson(
                    [a[c]["scores"][k] for c in MAP for k in CRITERIA],
                    [b[c]["scores"][k] for c in MAP for k in CRITERIA],
                ),
                "recall": pearson(
                    [a[c]["scores"]["defect_recall"] for c in MAP],
                    [b[c]["scores"]["defect_recall"] for c in MAP],
                ),
                "subjective": pearson(
                    [
                        a[c]["scores"][k]
                        for c in MAP
                        for k in CRITERIA
                        if k != "defect_recall"
                    ],
                    [
                        b[c]["scores"][k]
                        for c in MAP
                        for k in CRITERIA
                        if k != "defect_recall"
                    ],
                ),
            }
    spreads = []
    for c in MAP:
        for k in CRITERIA:
            vals = [j[c]["scores"][k] for j in js]
            if max(vals) - min(vals) >= 2:
                spreads.append(
                    {
                        "candidate": c,
                        "criterion": k,
                        "scores": dict(zip(names, vals)),
                        "spread": max(vals) - min(vals),
                    }
                )
    return {
        "grand": grand,
        "offsets": offsets,
        "correlations": corr,
        "spreadsGte2": spreads,
    }


def blocker_unique(js):
    rows = []
    for c in MAP:
        for d in [
            h["defectId"]
            for h in js[0][c]["defectHits"]
            if severity[h["defectId"]] == "blocker"
        ]:
            vals = [
                next(h["hit"] for h in j[c]["defectHits"] if h["defectId"] == d)
                for j in js
            ]
            if vals[2] != vals[0] and vals[0] == vals[1]:
                rows.append(
                    {
                        "candidate": c,
                        "defect": d,
                        "J1": vals[0],
                        "J2": vals[1],
                        "Gemini": vals[2],
                    }
                )
    return rows


def timings():
    vals = {"A": [], "B": []}
    for c, m in MAP.items():
        d = json.loads((ER / "blind" / (c + ".meta.json")).read_text())
        vals[m["variant"]].append(
            d.get(
                "duration_sec", d.get("finished_epoch", 0) - d.get("started_epoch", 0)
            )
        )
    return {
        v: {"mean": sum(xs) / len(xs), "sd": statistics.stdev(xs)}
        for v, xs in vals.items()
    }


def composite(scores):
    t = timings()
    prices = {"A": 3.47, "B": 4.13}
    fastest = min(x["mean"] for x in t.values())
    cheapest = min(prices.values())
    out = {}
    for v in ["A", "B"]:
        q = (scores["byVariant"][v]["overall"]["mean"] - 1) / 4
        s = fastest / t[v]["mean"]
        c = cheapest / prices[v]
        out[v] = {
            "quality": q,
            "speed": s,
            "cost": c,
            "registered": 0.6 * q + 0.15 * s + 0.25 * c,
            "tier3": 0.8 * q + 0.075 * s + 0.125 * c,
            "durationMeanSec": t[v]["mean"],
            "durationSd": t[v]["sd"],
            "unitPrice": prices[v],
        }
    return out


new_scores = score_summary([J1, J2, J3])
old_scores = score_summary([J1, J2, OLD3])
new_hits = hit_summary([J1, J2, J3])
old_hits = hit_summary([J1, J2, OLD3])
result = {
    "validJudgeModels": [
        "anthropic/claude-opus-5",
        "openai-codex/gpt-5.6-sol",
        "openrouter/google/gemini-3.1-pro-preview",
    ],
    "invalidHistoricalJudge": {
        "requested": "google/gemini-3-pro",
        "actual": "openai-codex/gpt-5.6-sol",
        "excluded": True,
    },
    "scores": new_scores,
    "oldInvalidScores": old_scores,
    "hits": new_hits,
    "oldInvalidHits": old_hits,
    "judges": judge_stats([J1, J2, J3], ["J1-Anthropic", "J2-OpenAI", "J3-Gemini"]),
    "geminiUniqueBlockerCells": blocker_unique([J1, J2, J3]),
    "composite": composite(new_scores),
    "gates": {
        "hardnessHold": new_scores["byVariant"]["A"]["defect_recall"]["mean"] >= 4.8,
        "criterionWins": {
            k: (
                abs(
                    new_scores["byVariant"]["B"][k]["mean"]
                    - new_scores["byVariant"]["A"][k]["mean"]
                )
                > max(
                    new_scores["byVariant"]["A"][k]["sd"],
                    new_scores["byVariant"]["B"][k]["sd"],
                )
            )
            for k in CRITERIA + ["overall"]
        },
        "allBlockersMajorityHit": new_hits["bySeverity"]["blocker"]["A"]["majority"]
        == new_hits["bySeverity"]["blocker"]["A"]["denominator"]
        and new_hits["bySeverity"]["blocker"]["B"]["majority"]
        == new_hits["bySeverity"]["blocker"]["B"]["denominator"],
    },
    "frozenCandidateBlockerCountsPerArtifact": {"A": 4.35, "B": 4.30},
}
Path(
    "tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/recomputed-metrics.json"
).write_text(json.dumps(result, indent=2) + "\n")
print(
    json.dumps(
        {
            "means": new_scores["byVariant"],
            "hits": new_hits["byVariant"],
            "correlations": result["judges"]["correlations"],
            "spreads": len(result["judges"]["spreadsGte2"]),
            "uniqueBlockers": result["geminiUniqueBlockerCells"],
            "composite": result["composite"],
            "gates": result["gates"],
        },
        indent=2,
    )
)
