#!/usr/bin/env python3
"""Corpus statistics for SEAMS seam plans — the measurement tool behind
issues #34/#35 (plan lean-out before/after comparison).

Usage:
    tools/plan-corpus-stats.py <root> [--since YYYY-MM-DD] [--until YYYY-MM-DD]

<root> is scanned recursively for .seams/*/NNNN-*-plan.md artifacts, e.g.:
    tools/plan-corpus-stats.py ~/projects/cadence/.worktrees
    tools/plan-corpus-stats.py ~/projects/cadence/.worktrees --since 2026-07-29

Reports, per tier: plan counts, avg nonblank body lines vs guideline
(T1 60 / T2 150 / T3 250), section line shares, code-fence share, and
'None'-only section frequency. Also cross-plan / master-plan shingle
containment (verbatim-overlap check) and top repeated lines.

Baseline (pre 2026-07-29, 59 plans / 9 issues): T1 avg 109, T2 avg 204,
T3 avg 334 lines; T3 24% code-fenced; Code Changes + Test Plan + Design
Decisions = 65% of T3 volume; cross-plan verbatim overlap ~3%.
"""

import argparse
import glob
import os
import re
from collections import Counter, defaultdict

GUIDELINE = {"1": 60, "2": 150, "3": 250}

CANON = [
    ("human summary", "Human Summary"),
    ("tier 3 callout", "Tier3 Callout (legacy)"),
    ("discovery", "Discovery"),
    ("design decision", "Design Decisions"),
    ("proposed code change", "Code Changes"),
    ("proposed plan change", "Plan Changes"),
    ("test plan", "Test Plan"),
    ("risk", "Risks"),
    ("deferred cleanup", "Deferred Cleanup"),
    ("dependen", "Dependencies"),
    ("seam boundary", "Seam Boundary"),
    ("tier rationale", "Tier Rationale"),
    ("production deploy", "Deploy Safety"),
    ("_preamble", "_preamble"),
]


def canon(name):
    n = name.lower()
    for key, c in CANON:
        if key in n:
            return c
    return "Other"


def read_text(path):
    with open(path, errors="replace") as fh:
        return fh.read()


def parse(path):
    txt = read_text(path)
    fm, body = {}, txt
    lines = txt.splitlines()
    if lines and lines[0].strip() == "---":
        end = next((i for i, l in enumerate(lines[1:], 1) if l.strip() == "---"), None)
        if end:
            for l in lines[1:end]:
                m = re.match(r"^(\w+):\s*(.*)$", l)
                if m:
                    fm[m.group(1)] = m.group(2).strip().strip('"')
            body = "\n".join(lines[end + 1 :])
    return fm, body


def norm(text):
    text = re.sub(r"[^a-z0-9 ]+", " ", text.strip().lower())
    return re.sub(r"\s+", " ", text)


def shingles(text, n=8):
    w = norm(text).split()
    return {tuple(w[i : i + n]) for i in range(len(w) - n + 1)}


def sections(body):
    out, cur = defaultdict(list), "_preamble"
    for l in body.splitlines():
        m = re.match(r"^##\s+(.*)", l)
        if m:
            cur = m.group(1).strip()
        else:
            out[cur].append(l)
    return out


def stats(v):
    if not v:
        return "n/a"
    v = sorted(v)
    return f"median {100 * v[len(v) // 2]:.1f}%  mean {100 * sum(v) / len(v):.1f}%  max {100 * v[-1]:.1f}%"


def load_plans(root, since, until):
    """Parse every seam plan under root, keeping those inside the date window."""
    paths = sorted(glob.glob(f"{root}/**/.seams/*/*-plan.md", recursive=True))
    data = []
    for p in paths:
        fm, body = parse(p)
        created = fm.get("created_at", "")
        if since and created < since:
            continue
        if until and created > until:
            continue
        nonblank = [l for l in body.splitlines() if l.strip()]
        infence, fence = False, 0
        for l in nonblank:
            if l.strip().startswith("```"):
                infence, fence = not infence, fence + 1
            elif infence:
                fence += 1
        data.append(
            {
                "path": p,
                "fm": fm,
                "body": body,
                "secs": sections(body),
                "issue": fm.get("issue", "?"),
                "tier": fm.get("tier", "?"),
                "nlines": len(nonblank),
                "fenced": fence,
                "sh": shingles(body),
            }
        )
    return data


def report_tiers(data):
    print("\n=== Per-tier: length vs guideline, code-fence share, section shares ===")
    for tier in ["1", "2", "3"]:
        sub = [d for d in data if d["tier"] == tier]
        if not sub:
            continue
        tot = sum(d["nlines"] for d in sub)
        fence = sum(d["fenced"] for d in sub)
        over = sum(1 for d in sub if d["nlines"] > GUIDELINE[tier])
        print(
            f"\nTier {tier}: {len(sub)} plans, avg {tot // len(sub)} lines "
            f"(guideline {GUIDELINE[tier]}; {over} over), code-fenced {100 * fence / tot:.0f}%"
        )
        agg = Counter()
        for d in sub:
            for name, lines in d["secs"].items():
                agg[canon(name)] += len([l for l in lines if l.strip()])
        for name, n in agg.most_common(10):
            print(f"  {n:6d}  {100 * n / tot:5.1f}%  {name}")


def report_empty_sections(data):
    print("\n=== 'None'-only sections (candidates already omissible) ===")
    none_ct, sec_ct = Counter(), Counter()
    for d in data:
        for name, lines in d["secs"].items():
            c = canon(name)
            content = " ".join(l.strip() for l in lines if l.strip())
            sec_ct[c] += 1
            if len(content) < 80 and (
                "none" in content.lower()
                or "unchanged" in content.lower()
                or not content
            ):
                none_ct[c] += 1
    for name, n in none_ct.most_common(8):
        print(f"  {name}: {n}/{sec_ct[name]} ({100 * n / sec_ct[name]:.0f}%)")


def report_overlap(data):
    print("\n=== Verbatim overlap (8-word shingle containment) ===")
    within, cross = [], []
    for i, a in enumerate(data):
        if not a["sh"]:
            continue
        bw = bc = 0.0
        for j, b in enumerate(data):
            if i == j or not b["sh"]:
                continue
            c = len(a["sh"] & b["sh"]) / len(a["sh"])
            if a["issue"] == b["issue"]:
                bw = max(bw, c)
            else:
                bc = max(bc, c)
        within.append(bw)
        cross.append(bc)
    print(f"  vs best same-issue plan:  {stats(within)}")
    print(f"  vs best other-issue plan: {stats(cross)}")

    mp = []
    for d in data:
        pd = d["fm"].get("plan_doc", "")
        wt = d["path"].split("/.seams/")[0]
        f = os.path.join(wt, pd)
        if pd and os.path.exists(f) and d["sh"]:
            msh = shingles(read_text(f))
            if msh:
                mp.append(len(d["sh"] & msh) / len(d["sh"]))
    print(f"  restating master plan ({len(mp)} resolvable): {stats(mp)}")


def report_repeated_lines(data):
    print(
        "\n=== Top repeated lines (>=5 plans; format ceremony vs real duplication) ==="
    )
    line_ct = Counter()
    for d in data:
        for l in {norm(l) for l in d["body"].splitlines() if len(norm(l).split()) >= 4}:
            line_ct[l] += 1
    for l, n in line_ct.most_common(10):
        if n >= 5:
            print(f"  {n:3d}x  {l[:100]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("root")
    ap.add_argument("--since", help="only plans with created_at >= this date")
    ap.add_argument("--until", help="only plans with created_at <= this date")
    args = ap.parse_args()

    data = load_plans(os.path.expanduser(args.root), args.since, args.until)
    window = f"since={args.since or 'beginning'} until={args.until or 'now'}"
    print(
        f"Plans: {len(data)} ({window}); total nonblank body lines: {sum(d['nlines'] for d in data)}"
    )
    if not data:
        return

    report_tiers(data)
    report_empty_sections(data)
    report_overlap(data)
    report_repeated_lines(data)


if __name__ == "__main__":
    main()
