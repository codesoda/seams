#!/usr/bin/env python3
"""Human review harness for the P0 reference set.

Workspace: results/human-review/human-reference-WIP.json  (human-owned)
Source draft (read-only): results/ai-first-pass/merged-draft.json

Commands
--------
  init [--blank]        Create the WIP file. Default seeds from the AI draft;
                        --blank seeds empty labels for a fully independent pass.
  show N [--blind]      Show candidate N: artifact + answer-key defects
                        (+ draft labels unless --blind).
  set N ...             Edit a label (see below).
  mark N [--note "..."] Mark candidate N human-reviewed (required for sign-off).
  unmark N              Undo mark.
  status                Progress + outstanding items.
  ruling                Apply a systematic bulk ruling (interactive list).
  diff N                Show where your WIP now differs from the AI draft.
  signoff --name "..."  Set adjudicator identity + completedAt, type=human.
  build                 Copy WIP -> reference-set/human-reference.json.

set examples
------------
  review.py set 12 --defect 24 --hit false --evidence "no quoted runbook link"
  review.py set 12 --defect 3 --severity blocker
  review.py set 12 --score anchoring=3 --score slop=4
  review.py set 12 --finding finding-19 --false-positive false
"""

import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RESULTS = os.path.abspath(os.path.join(HERE, ".."))
REPO = os.path.abspath(os.path.join(HERE, "../../../../../.."))
DRAFT = os.path.join(RESULTS, "ai-first-pass/merged-draft.json")
WIP = os.path.join(HERE, "human-reference-WIP.json")
BLIND = os.path.join(RESULTS, "corpus/blind")
KEY = os.path.join(
    REPO, "tools/bakeoff/bakeoffs/hard-review-fixtures/tasks/answer-key.md"
)
REF_OUT = os.path.join(RESULTS, "reference-set/human-reference.json")
VALIDATOR = os.path.join(RESULTS, "ai-first-pass/validate_reference.py")

EXPECTED = {"P1": 17, "P2": 28, "P3": 29, "R1": 30}
FIXTURE_OF = lambda n: (
    "P1" if n <= 10 else "P2" if n <= 20 else "P3" if n <= 30 else "R1"
)
KEY_SECTION = {
    "P1": "Fixture P1",
    "P2": "Fixture P2",
    "P3": "Fixture P3",
    "R1": "Fixture R1",
}

C = {
    "h": "\033[1;36m",
    "g": "\033[32m",
    "r": "\033[31m",
    "y": "\033[33m",
    "d": "\033[2m",
    "b": "\033[1m",
    "x": "\033[0m",
}
if not sys.stdout.isatty():
    C = {k: "" for k in C}


def load(path):
    with open(path) as f:
        return json.load(f)


def save(obj, path):
    with open(path, "w") as f:
        json.dump(obj, f, indent=2)


def wip():
    if not os.path.exists(WIP):
        sys.exit("No WIP file. Run:  review.py init")
    return load(WIP)


def get_cand(doc, n):
    cid = f"candidate-{n}"
    for c in doc["candidates"]:
        if c["candidate"] == cid:
            return c
    sys.exit(f"{cid} not found")


def key_defects(fixture):
    """Parse the answer-key table rows for one fixture."""
    txt = open(KEY).read()
    start = txt.index("## " + KEY_SECTION[fixture])
    nxt = [m.start() for m in re.finditer(r"^## ", txt[start + 3 :], re.MULTILINE)]
    end = start + 3 + nxt[0] if nxt else len(txt)
    rows = []
    for line in txt[start:end].splitlines():
        m = re.match(
            r"^\|\s*(\d+)\s*\|\s*([^|]+?)\s*\|\s*([^|]*?)\s*\|\s*(.+?)\s*\|$", line
        )
        if m:
            rows.append(
                {
                    "id": m.group(1),
                    "severity": m.group(2).strip(),
                    "location": m.group(3).strip(),
                    "defect": m.group(4).strip(),
                }
            )
    return rows


def cmd_init(a):
    if os.path.exists(WIP) and not a.force:
        sys.exit(
            f"WIP already exists: {WIP}\nUse --force to overwrite (loses your edits)."
        )
    if a.blank:
        doc = load(DRAFT)
        doc["referenceVersion"] = "p0-human-reference-v1-WIP"
        for c in doc["candidates"]:
            n = EXPECTED[c["fixture"]]
            c["defectHits"] = [
                {
                    "defectId": str(i),
                    "hit": None,
                    "severityObserved": None,
                    "severityCorrect": None,
                    "evidence": "",
                    "confidence": "",
                    "notes": "",
                }
                for i in range(1, n + 1)
            ]
            c["findings"] = []
            c["scores"] = {"anchoring": None, "slop": None, "format_quality": None}
            c["uncertainties"] = []
            c["notes"] = ""
            c["humanReviewed"] = False
        src = "blank (fully independent pass)"
    else:
        doc = load(DRAFT)
        doc["referenceVersion"] = "p0-human-reference-v1-WIP"
        for c in doc["candidates"]:
            c["humanReviewed"] = False
        src = "seeded from AI draft"
    doc["adjudicator"] = {
        "type": "human",
        "nameOrHandle": "",
        "completedAt": None,
        "independentOfJudgeOutputs": True,
    }
    save(doc, WIP)
    print(f"{C['g']}Created{C['x']} {WIP}\n  mode: {src}\n  next: review.py show 1")


def cmd_show(a):
    n = a.n
    fx = FIXTURE_OF(n)
    art = os.path.join(BLIND, f"candidate-{n}.md")
    print(
        f"{C['h']}{'=' * 78}\n CANDIDATE-{n}   fixture {fx}   ({EXPECTED[fx]} seeded defects)\n{'=' * 78}{C['x']}"
    )
    print(f"\n{C['b']}--- ARTIFACT ---{C['x']}\n")
    print(open(art).read().rstrip())
    print(f"\n{C['b']}--- ANSWER KEY: {fx} ---{C['x']}\n")
    for d in key_defects(fx):
        bait = "  <BAIT>" if "bait" in d["severity"] else ""
        sev = d["severity"].replace(" ⚠ bait", "")
        col = C["r"] if sev == "blocker" else C["y"] if sev == "major" else C["d"]
        print(f"{col}#{d['id']:>2} [{sev}]{C['x']}{bait}  {d['location']}")
        print(f"     {C['d']}{d['defect'][:300]}{C['x']}")
    if not a.blind:
        doc = wip()
        c = get_cand(doc, n)
        print(f"\n{C['b']}--- DRAFT LABELS (candidate-{n}) ---{C['x']}\n")
        hits = [h for h in c["defectHits"] if h.get("hit")]
        miss = [h for h in c["defectHits"] if h.get("hit") is False]
        print(
            f"recall {len(hits)}/{EXPECTED[fx]}   scores {c['scores']}   "
            f"reviewed={c.get('humanReviewed')}"
        )
        print(f"\n{C['g']}HITS{C['x']}")
        for h in hits:
            flag = (
                f" {C['r']}[sev wrong: {h['severityObserved']}]{C['x']}"
                if h.get("severityCorrect") is False
                else ""
            )
            lc = f" {C['y']}[LOW CONF]{C['x']}" if h.get("confidence") == "low" else ""
            print(f"  #{h['defectId']:>2} {h.get('severityObserved')}{flag}{lc}")
            print(f"      {C['d']}ev: {str(h.get('evidence'))[:160]}{C['x']}")
        print(f"\n{C['r']}MISSES{C['x']}")
        for h in miss:
            print(f"  #{h['defectId']:>2}  {C['d']}{str(h.get('notes'))[:140]}{C['x']}")
        fps = [f for f in c["findings"] if f.get("falsePositive")]
        if fps:
            print(f"\n{C['r']}FALSE POSITIVES{C['x']}")
            for f in fps:
                print(
                    f"  {f['id']} [{f.get('severityObserved')}] {str(f.get('textOrLocation'))[:120]}"
                )
        if c["uncertainties"]:
            print(f"\n{C['y']}UNCERTAINTIES (drafter knew it was guessing){C['x']}")
            for u in c["uncertainties"]:
                print(
                    f"  [{u.get('kind')}] defect {u.get('defectId')} -> {u.get('decision')}"
                )
                print(f"      {C['d']}{str(u.get('reason'))[:220]}{C['x']}")
        print(f"\n{C['d']}notes: {c.get('notes', '')}{C['x']}")
    print(f"\n{C['h']}{'=' * 78}{C['x']}")
    print(
        f"edit:  review.py set {n} --defect ID --hit true|false [--severity S] [--evidence '...']"
    )
    print(f"done:  review.py mark {n}")


def cmd_set(a):
    doc = wip()
    c = get_cand(doc, a.n)
    changed = []
    if a.defect:
        h = next((x for x in c["defectHits"] if x["defectId"] == a.defect), None)
        if not h:
            sys.exit(f"defect {a.defect} not in candidate-{a.n}")
        if a.hit is not None:
            h["hit"] = a.hit == "true"
            changed.append(f"defect {a.defect} hit={h['hit']}")
            if not h["hit"]:
                h["severityObserved"] = None
                h["severityCorrect"] = None
        if a.severity:
            h["severityObserved"] = a.severity
            changed.append(f"defect {a.defect} severity={a.severity}")
        if a.severity_correct is not None:
            h["severityCorrect"] = a.severity_correct == "true"
            changed.append(f"defect {a.defect} severityCorrect={h['severityCorrect']}")
        if a.evidence:
            h["evidence"] = a.evidence
            changed.append("evidence")
        if a.confidence:
            h["confidence"] = a.confidence
            changed.append(f"confidence={a.confidence}")
        if a.notes:
            h["notes"] = a.notes
            changed.append("notes")
        h["humanEdited"] = True
    if a.finding:
        f = next((x for x in c["findings"] if x["id"] == a.finding), None)
        if not f:
            sys.exit(f"finding {a.finding} not in candidate-{a.n}")
        if a.false_positive is not None:
            f["falsePositive"] = a.false_positive == "true"
            f["supported"] = not f["falsePositive"]
            changed.append(f"{a.finding} falsePositive={f['falsePositive']}")
        if a.severity:
            f["severityObserved"] = a.severity
            changed.append(f"{a.finding} severity={a.severity}")
        if a.evidence:
            f["evidence"] = a.evidence
            changed.append("evidence")
        f["humanEdited"] = True
    for s in a.score or []:
        k, v = s.split("=")
        if k not in ("anchoring", "slop", "format_quality"):
            sys.exit(f"bad score key {k}")
        c["scores"][k] = int(v)
        changed.append(f"score {k}={v}")
    if a.cand_notes:
        c["notes"] = a.cand_notes
        changed.append("candidate notes")
    if not changed:
        sys.exit("nothing to change; see --help")
    save(doc, WIP)
    print(f"{C['g']}candidate-{a.n}:{C['x']} " + "; ".join(changed))


def cmd_mark(a):
    doc = wip()
    c = get_cand(doc, a.n)
    fx = c["fixture"]
    problems = []
    for h in c["defectHits"]:
        if h.get("hit") is None:
            problems.append(f"defect {h['defectId']} undecided")
        elif h["hit"] and not h.get("severityObserved"):
            problems.append(f"defect {h['defectId']} hit without severity")
    for k, v in c["scores"].items():
        if not isinstance(v, int):
            problems.append(f"score {k} unset")
    if problems and not a.force:
        print(f"{C['r']}cannot mark candidate-{a.n}:{C['x']}")
        for p in problems[:10]:
            print("  -", p)
        sys.exit("use --force to override")
    c["humanReviewed"] = True
    if a.note:
        c["humanNote"] = a.note
    save(doc, WIP)
    done = sum(1 for x in doc["candidates"] if x.get("humanReviewed"))
    print(f"{C['g']}marked candidate-{a.n} reviewed{C['x']}  ({done}/40)")
    nxt = next(
        (x["candidate"] for x in doc["candidates"] if not x.get("humanReviewed")), None
    )
    if nxt:
        print(f"next: review.py show {nxt.split('-')[1]}")
    else:
        print(
            'all 40 reviewed -> review.py signoff --name "you"  then  review.py build'
        )


def cmd_unmark(a):
    doc = wip()
    get_cand(doc, a.n)["humanReviewed"] = False
    save(doc, WIP)
    print(f"unmarked candidate-{a.n}")


def cmd_status(a):
    doc = wip()
    done = [c for c in doc["candidates"] if c.get("humanReviewed")]
    todo = [c for c in doc["candidates"] if not c.get("humanReviewed")]
    print(f"{C['b']}reviewed {len(done)}/40{C['x']}")
    if todo:
        ids = [c["candidate"].split("-")[1] for c in todo]
        print(f"remaining: {', '.join(ids)}")
    lowconf = [
        (c["candidate"], h["defectId"])
        for c in doc["candidates"]
        for h in c["defectHits"]
        if h.get("hit") and h.get("confidence") == "low" and not h.get("humanEdited")
    ]
    print(f"\nlow-confidence hits not yet human-edited: {len(lowconf)}")
    for cid, d in lowconf[:15]:
        print(f"  {cid} defect {d}")
    if len(lowconf) > 15:
        print(f"  ... +{len(lowconf) - 15} more")
    edits = sum(
        1 for c in doc["candidates"] for h in c["defectHits"] if h.get("humanEdited")
    )
    print(f"\nhuman edits so far: {edits}")
    adj = doc.get("adjudicator", {})
    print(
        f"adjudicator: {adj.get('nameOrHandle') or '(unset)'}  completedAt={adj.get('completedAt')}"
    )


def cmd_ruling(a):
    """Bulk-apply a systematic ruling across candidates."""
    doc = wip()
    targets = []
    for c in doc["candidates"]:
        if a.fixture and c["fixture"] != a.fixture:
            continue
        for h in c["defectHits"]:
            if h["defectId"] in a.defects and h.get("hit") is not None:
                if a.only_low_conf and h.get("confidence") != "low":
                    continue
                targets.append((c["candidate"], h))
    if not targets:
        sys.exit("no matching labels")
    print(f"will set hit={a.hit} on {len(targets)} labels:")
    for cid, h in targets[:20]:
        print(
            f"  {cid} defect {h['defectId']} (was hit={h['hit']}, conf={h.get('confidence')})"
        )
    if len(targets) > 20:
        print(f"  ... +{len(targets) - 20} more")
    if not a.yes:
        sys.exit("\nre-run with --yes to apply")
    for cid, h in targets:
        h["hit"] = a.hit == "true"
        h["humanEdited"] = True
        if a.reason:
            h["notes"] = (h.get("notes", "") + f" | HUMAN RULING: {a.reason}").strip(
                " |"
            )
        if not h["hit"]:
            h["severityObserved"] = None
            h["severityCorrect"] = None
        h["confidence"] = "high"
    save(doc, WIP)
    print(f"{C['g']}applied to {len(targets)} labels{C['x']}")


def cmd_diff(a):
    draft = load(DRAFT)
    doc = wip()
    dc = get_cand(draft, a.n)
    wc = get_cand(doc, a.n)
    rows = []
    for dh, wh in zip(dc["defectHits"], wc["defectHits"]):
        if dh.get("hit") != wh.get("hit") or dh.get("severityObserved") != wh.get(
            "severityObserved"
        ):
            rows.append(
                f"  defect {dh['defectId']}: draft hit={dh.get('hit')}/{dh.get('severityObserved')}"
                f"  ->  yours hit={wh.get('hit')}/{wh.get('severityObserved')}"
            )
    if dc["scores"] != wc["scores"]:
        rows.append(f"  scores: draft {dc['scores']} -> yours {wc['scores']}")
    print(f"{C['b']}candidate-{a.n} diff vs AI draft{C['x']}")
    print("\n".join(rows) if rows else "  (identical to draft)")


def cmd_signoff(a):
    doc = wip()
    todo = [c["candidate"] for c in doc["candidates"] if not c.get("humanReviewed")]
    if todo and not a.force:
        print(
            f"{C['r']}{len(todo)} candidates not yet reviewed:{C['x']} {', '.join(todo[:10])}"
        )
        sys.exit(
            "Per the work order, stop with an incomplete report rather than signing off early.\n"
            "Use --force only to record a deliberate partial state."
        )
    doc["adjudicator"] = {
        "type": "human",
        "nameOrHandle": a.name,
        "completedAt": a.date or datetime.date.today().isoformat(),
        "independentOfJudgeOutputs": True,
    }
    doc["referenceVersion"] = "p0-human-reference-v1"
    save(doc, WIP)
    print(
        f"{C['g']}signed off as {a.name}{C['x']} ({doc['adjudicator']['completedAt']})"
    )
    print("next: review.py build")


def cmd_build(a):
    doc = wip()
    todo = [c["candidate"] for c in doc["candidates"] if not c.get("humanReviewed")]
    if todo and not a.force:
        sys.exit(
            f"{len(todo)} candidates unreviewed; refusing to build. "
            f"Use --force to write a partial set (it will fail validation)."
        )
    adj = doc.get("adjudicator")
    if not (adj and adj.get("nameOrHandle")) and not a.force:
        sys.exit('No adjudicator recorded. Run: review.py signoff --name "..."')
    out = json.loads(json.dumps(doc))
    for c in out["candidates"]:
        c.pop("humanReviewed", None)
        c.pop("humanNote", None)
        for h in c["defectHits"]:
            h.pop("humanEdited", None)
        for f in c["findings"]:
            f.pop("humanEdited", None)
    os.makedirs(os.path.dirname(REF_OUT), exist_ok=True)
    if os.path.exists(REF_OUT):
        shutil.copy2(REF_OUT, REF_OUT + ".prev")
        print(f"{C['d']}backed up existing -> human-reference.json.prev{C['x']}")
    save(out, REF_OUT)
    print(f"{C['g']}wrote{C['x']} {REF_OUT}")
    val = os.path.join(os.path.dirname(REF_OUT), "validation.json")
    r = subprocess.run([sys.executable, VALIDATOR, REF_OUT, "--out", val])
    print(f"\nvalidation.json -> {val}")
    if r.returncode == 0:
        print(
            f"{C['g']}VALIDATION PASSED{C['x']} — update reference-set/README.md, then freeze."
        )
    else:
        print(
            f"{C['r']}validation failed{C['x']} — fix the reported checks and re-run build."
        )


def main():
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    q = sub.add_parser("init")
    q.add_argument("--blank", action="store_true")
    q.add_argument("--force", action="store_true")
    q.set_defaults(f=cmd_init)

    q = sub.add_parser("show")
    q.add_argument("n", type=int)
    q.add_argument("--blind", action="store_true")
    q.set_defaults(f=cmd_show)

    q = sub.add_parser("set")
    q.add_argument("n", type=int)
    q.add_argument("--defect")
    q.add_argument("--finding")
    q.add_argument("--hit", choices=["true", "false"])
    q.add_argument("--severity", choices=["blocker", "major", "minor"])
    q.add_argument("--severity-correct", choices=["true", "false"])
    q.add_argument("--false-positive", choices=["true", "false"])
    q.add_argument("--evidence")
    q.add_argument("--confidence", choices=["high", "medium", "low"])
    q.add_argument("--notes")
    q.add_argument("--cand-notes")
    q.add_argument("--score", action="append")
    q.set_defaults(f=cmd_set)

    q = sub.add_parser("mark")
    q.add_argument("n", type=int)
    q.add_argument("--note")
    q.add_argument("--force", action="store_true")
    q.set_defaults(f=cmd_mark)

    q = sub.add_parser("unmark")
    q.add_argument("n", type=int)
    q.set_defaults(f=cmd_unmark)
    q = sub.add_parser("status")
    q.set_defaults(f=cmd_status)

    q = sub.add_parser("ruling")
    q.add_argument("--defects", nargs="+", required=True)
    q.add_argument("--fixture", choices=["P1", "P2", "P3", "R1"])
    q.add_argument("--hit", choices=["true", "false"], required=True)
    q.add_argument("--only-low-conf", action="store_true")
    q.add_argument("--reason")
    q.add_argument("--yes", action="store_true")
    q.set_defaults(f=cmd_ruling)

    q = sub.add_parser("diff")
    q.add_argument("n", type=int)
    q.set_defaults(f=cmd_diff)

    q = sub.add_parser("signoff")
    q.add_argument("--name", required=True)
    q.add_argument("--date")
    q.add_argument("--force", action="store_true")
    q.set_defaults(f=cmd_signoff)

    q = sub.add_parser("build")
    q.add_argument("--force", action="store_true")
    q.set_defaults(f=cmd_build)

    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
