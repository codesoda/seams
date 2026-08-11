#!/usr/bin/env python3
"""Corpus statistics for SEAMS seam plans and reports — the measurement tool
behind issues #34/#35 (plan/report lean-out before/after comparison).

Usage:
    tools/plan-corpus-stats.py <root> [<root> ...] \\
        [--since YYYY-MM-DD] [--until YYYY-MM-DD] \\
        [--exclude PATTERN ...] [--json]

Each <root> is scanned recursively for .seams/*/NNNN-*-plan.md and
NNNN-*-report.md artifacts, e.g.:
    tools/plan-corpus-stats.py ~/projects/cadence/.worktrees
    tools/plan-corpus-stats.py rootA rootB --since 2026-07-29

Multiple roots are unioned. Copies with the same issue, seam id, artifact kind,
and parsed body are collapsed to one canonical record; an included/excluded
manifest is printed. --exclude drops paths by substring or glob (repeatable)
for superseded copies whose bodies differ. Plans and reports are reported
separately.

Reports, per tier: counts, avg nonblank body lines vs guideline
(T1 60 / T2 150 / T3 250), section line shares, code-fence share, and
'None'-only section frequency. Also a hard-cap / waiver audit (nonblank body
over 2x guideline, split by whether a `length_waiver` front-matter key is
present), cross-plan / master-plan shingle containment, and top repeated lines.
`--json` emits one deduped record per artifact for downstream reuse (issue #11
observability/evaluation extractor bridge — data only, no routing).

Baseline (pre 2026-07-29, 59 plans / 9 issues): T1 avg 109, T2 avg 204,
T3 avg 334 lines; T3 24% code-fenced; Code Changes + Test Plan + Design
Decisions = 65% of T3 volume; cross-plan verbatim overlap ~3%. See
docs/performance.md for the durable #34 lean-out before/after scorecard and
the exact reproducing command over the analyst-local measurement roots.
"""

import argparse
import fnmatch
import glob
import hashlib
import json
import os
import re
from collections import Counter, defaultdict

GUIDELINE = {"1": 60, "2": 150, "3": 250}
HARD_CAP_MULT = 2  # nonblank body over HARD_CAP_MULT x guideline is over-cap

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


def body_hash(body):
    """Hash the exact parsed body; punctuation and whitespace remain significant."""
    return hashlib.sha256(body.encode("utf-8")).hexdigest()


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


def artifact_kind(path):
    base = os.path.basename(path)
    if base.endswith("-report.md"):
        return "report"
    return "plan"


def load_artifacts(roots, since, until):
    """Parse every seam plan and report under the given roots, keeping those
    inside the date window. Roots are unioned; results are path-sorted."""
    paths = []
    for root in roots:
        root = os.path.expanduser(root)
        for suffix in ("*-plan.md", "*-report.md"):
            paths += glob.glob(f"{root}/**/.seams/*/{suffix}", recursive=True)
    data = []
    for p in sorted(set(paths)):
        fm, body = parse(p)
        created = fm.get("created_at", "")
        # An undated artifact cannot be placed defensibly in either side of a
        # bounded window. Keep it only for unbounded corpus scans.
        if (since or until) and not created:
            continue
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
        tier = fm.get("tier", "?")
        over_cap = tier in GUIDELINE and len(nonblank) > HARD_CAP_MULT * GUIDELINE[tier]
        data.append(
            {
                "path": p,
                "kind": artifact_kind(p),
                "fm": fm,
                "body": body,
                "secs": sections(body),
                "issue": fm.get("issue", "?"),
                "seam_id": fm.get("seam_id", ""),
                "tier": tier,
                "nlines": len(nonblank),
                "fenced": fence,
                "created_at": created,
                "waiver": "length_waiver" in fm,
                "over_cap": over_cap,
                "hash": body_hash(body),
                "sh": shingles(body),
            }
        )
    return data


def apply_excludes(data, patterns):
    """Drop artifacts whose path matches any --exclude pattern (substring or
    fnmatch glob). Returns (kept, excluded)."""
    if not patterns:
        return data, []
    kept, excluded = [], []
    for d in data:
        p = d["path"]
        if any(pat in p or fnmatch.fnmatch(p, pat) for pat in patterns):
            excluded.append(d)
        else:
            kept.append(d)
    return kept, excluded


def dedup(data):
    """Collapse identical copies of the same logical artifact.

    Identity includes kind, issue, and seam id so two legitimate artifacts with
    identical bodies never collapse. Artifacts missing issue/seam identity are
    retained independently because deduplicating them would be guesswork.
    """
    seen = {}
    unique, dup_map = [], {}
    for d in sorted(data, key=lambda x: x["path"]):
        identified = d["issue"] not in ("", "?") and bool(d["seam_id"])
        key = (d["kind"], d["issue"], d["seam_id"], d["hash"])
        if identified and key in seen:
            dup_map[d["path"]] = seen[key]
        else:
            if identified:
                seen[key] = d["path"]
            unique.append(d)
    return unique, dup_map


def report_manifest(raw_n, unique, excluded_pattern, dup_map):
    # `unique` is the post-dedup set; raw_n = len(unique) + collapsed + excluded.
    print("\n=== Corpus manifest (dedup + exclude) ===")
    print(
        f"deduped {len(unique)} of {raw_n} artifacts "
        f"({raw_n} raw, {len(unique)} unique; "
        f"{len(dup_map)} identical artifact copies collapsed, "
        f"{len(excluded_pattern)} excluded by pattern)"
    )
    if dup_map:
        print("  collapsed duplicates (dropped -> canonical):")
        for dropped, canonical in sorted(dup_map.items()):
            print(f"    {dropped}\n      -> {canonical}")
    if excluded_pattern:
        print("  excluded by --exclude pattern:")
        for d in excluded_pattern:
            print(f"    {d['path']}")


def report_tiers(data, label):
    print(f"\n=== {label}: length vs guideline, code-fence share, section shares ===")
    for tier in ["1", "2", "3"]:
        sub = [d for d in data if d["tier"] == tier]
        if not sub:
            continue
        tot = sum(d["nlines"] for d in sub)
        fence = sum(d["fenced"] for d in sub)
        over = sum(1 for d in sub if d["nlines"] > GUIDELINE[tier])
        print(
            f"\nTier {tier}: {len(sub)} artifacts, avg {tot // len(sub)} lines "
            f"(guideline {GUIDELINE[tier]}; {over} over), code-fenced {100 * fence / tot:.0f}%"
        )
        agg = Counter()
        for d in sub:
            for name, lines in d["secs"].items():
                agg[canon(name)] += len([l for l in lines if l.strip()])
        for name, n in agg.most_common(10):
            print(f"  {n:6d}  {100 * n / tot:5.1f}%  {name}")


def report_waivers(data, label):
    noun = label.lower()
    print(
        f"\n=== {label} hard-cap / waiver audit "
        "(nonblank body > 2x tier guideline) ==="
    )
    over = [d for d in data if d["over_cap"]]
    waived = [d for d in over if d["waiver"]]
    silent = [d for d in over if not d["waiver"]]
    print(
        f"  {len(over)}/{len(data)} {noun} over 2x cap: "
        f"{len(waived)} waived (length_waiver present), "
        f"{len(silent)} silent over-cap (gate bypass risk)"
    )
    for d in sorted(silent, key=lambda x: -x["nlines"]):
        cap = HARD_CAP_MULT * GUIDELINE.get(d["tier"], 0)
        print(f"  SILENT T{d['tier']} {d['nlines']} lines (cap {cap}) {d['path']}")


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


def json_record(d):
    """One deduped, machine-readable record per artifact — the #11 extractor
    bridge (feature data only, no routing)."""
    tot = d["nlines"] or 1
    shares = Counter()
    for name, lines in d["secs"].items():
        shares[canon(name)] += len([l for l in lines if l.strip()])
    return {
        "path": d["path"],
        "kind": d["kind"],
        "issue": d["issue"],
        "seam_id": d["seam_id"],
        "tier": d["tier"],
        "created_at": d["created_at"],
        "nlines": d["nlines"],
        "fenced": d["fenced"],
        "fence_share": round(d["fenced"] / tot, 4),
        "section_shares": {k: round(v / tot, 4) for k, v in shares.items()},
        "waiver": d["waiver"],
        "over_cap": d["over_cap"],
    }


def main():
    ap = argparse.ArgumentParser(
        description="Corpus statistics for SEAMS seam plans and reports (#34/#35)."
    )
    ap.add_argument("roots", nargs="+", help="one or more corpus roots (unioned)")
    ap.add_argument("--since", help="only artifacts with created_at >= this date")
    ap.add_argument("--until", help="only artifacts with created_at <= this date")
    ap.add_argument(
        "--exclude",
        action="append",
        default=[],
        metavar="PATTERN",
        help="drop artifacts whose path matches (substring or glob); repeatable",
    )
    ap.add_argument(
        "--json",
        action="store_true",
        help="emit one deduped JSON record per artifact instead of the text report",
    )
    args = ap.parse_args()

    raw = load_artifacts(args.roots, args.since, args.until)
    kept, excluded_pattern = apply_excludes(raw, args.exclude)
    unique, dup_map = dedup(kept)
    plans = [d for d in unique if d["kind"] == "plan"]
    reports = [d for d in unique if d["kind"] == "report"]

    if args.json:
        print(json.dumps([json_record(d) for d in unique], indent=2))
        return

    window = f"since={args.since or 'beginning'} until={args.until or 'now'}"
    print(
        f"Artifacts: {len(unique)} unique "
        f"({len(plans)} plans, {len(reports)} reports); {window}; "
        f"total nonblank body lines: {sum(d['nlines'] for d in unique)}"
    )
    report_manifest(len(raw), unique, excluded_pattern, dup_map)
    if not unique:
        return

    if plans:
        report_tiers(plans, "PLANS per-tier")
    if reports:
        report_tiers(reports, "REPORTS per-tier")
    if plans:
        report_waivers(plans, "PLANS")
    if reports:
        report_waivers(reports, "REPORTS")
    if plans:
        report_empty_sections(plans)
        report_overlap(plans)
        report_repeated_lines(plans)


if __name__ == "__main__":
    main()
