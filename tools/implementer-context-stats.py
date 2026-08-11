#!/usr/bin/env python3
"""Quantify SEAMS seam-implementer context composition from pi session transcripts.

Read-only over the pi session directories supplied as arguments, e.g. the
~/.pi/agent/sessions/--...--<worktree>-- transcript directories for the
worktrees under measurement. Session dirs are supplied on argv (no baked-in
absolute paths), which also makes the transcript role-classifier + byte-bucketing
a reusable observability primitive for issue #11.

Classifies sessions by their pi session_info name (implementer: /implement|slot c\\d/,
planner: /\\bplan\\b/ excluding review/amend/apply/ship), which matches the
ledger role->session mapping in .seams/GH-*/records/ledger.jsonl.

Per session, splits content bytes (bytes/4 ~ tokens) into:
  user briefing / assistant text / thinking / tool-call args / tool results,
and tool results into:
  artifact   : read/grep of .seams/ or docs/plans/ files (plan re-reads)
  code_read_edited : reads of files the session later edited (legit impl reads)
  code_read_other  : reads of repo files never edited (exploration reads)
  search     : grep/find/ls tools + bash rg/grep/find/ls/cat/head/tail
  test       : cargo test/build/check/clippy/fmt, bugatti, cargo-agent.sh,
               seams verify, terraform plan/apply/validate/init
  git / seams_cli / bash_other / editres / subagent
Also: test-run count + output size distribution, exploration rounds before
first edit, and largest single tool-result dumps.

Note: system prompts are injected at runtime and NOT persisted in transcripts,
so they are excluded (a fixed per-invocation add-on, identical across roles).
"""

import argparse
import glob
import json
import os
import re
import statistics
from collections import Counter

TEST_RE = re.compile(
    r"cargo[- ](test|nextest|build|check|clippy|fmt)|scripts/cargo-agent\.sh|bugatti"
    r"|seams\s+verify|npm (test|run)|pnpm (test|run)|terraform (plan|apply|validate|init)",
    re.IGNORECASE,
)
SEARCH_RE = re.compile(r"^\s*(rg|grep|find|ls|cat|head|tail|wc|tree)\b", re.IGNORECASE)


def bucket(nm, args):
    if nm in ("read", "grep", "find", "ls"):
        p = str(args.get("path", ""))
        if ".seams/" in p or "docs/plans/" in p:
            return "artifact"
        if nm == "read":
            return ("read", p)
        return "search"
    if nm == "bash":
        cmd = str(args.get("command", ""))
        if TEST_RE.search(cmd):
            return "test"
        if SEARCH_RE.search(cmd):
            return "search"
        if re.search(r"\bgit\b", cmd):
            return "git"
        if re.search(r"\bseams\b", cmd):
            return "seams_cli"
        return "bash_other"
    if nm in ("edit", "write"):
        return "editres"
    if nm in ("agent", "task", "Agent"):
        return "subagent"
    return "toolother"


def content_bytes(c):
    if isinstance(c, str):
        return len(c)
    return sum(
        len(x.get("text", x.get("thinking", "")))
        if x.get("type") in ("text", "thinking")
        else len(json.dumps(x))
        for x in c
    )


def pct(part, total):
    return f"{100 * part / total:.0f}%"


def read_events(path):
    """Yield parsed JSONL records, skipping lines the writer left truncated."""
    with open(path) as fh:
        for line in fh:
            try:
                yield json.loads(line)
            except json.JSONDecodeError:
                continue


def session_name(path):
    for o in read_events(path):
        if o.get("type") == "session_info":
            return o.get("name")
    return None


def analyze(f):
    calls, edited, pend, name = {}, set(), [], None
    s = Counter()
    tests = []
    expl_before = 0
    first_edit = False
    dumps = []
    for o in read_events(f):
        if o.get("type") == "session_info" and not name:
            name = o.get("name")
        if o.get("type") != "message":
            continue
        m = o["message"]
        r = m.get("role")
        c = m.get("content")
        if r == "user":
            s["user"] += content_bytes(c)
        elif r == "assistant":
            if isinstance(c, str):
                s["asst"] += len(c)
                continue
            for x in c:
                t = x.get("type")
                if t == "text":
                    s["asst"] += len(x.get("text", ""))
                elif t == "thinking":
                    s["think"] += len(x.get("thinking", ""))
                elif t == "toolCall":
                    nm = x.get("name", "")
                    a = x.get("arguments") or {}
                    s["callargs"] += len(json.dumps(a))
                    b = bucket(nm, a)
                    calls[x.get("id")] = (nm, a, b)
                    if nm in ("edit", "write"):
                        edited.add(os.path.normpath(str(a.get("path", ""))))
                        first_edit = True
                    if not first_edit and (
                        b in ("search", "artifact") or isinstance(b, tuple)
                    ):
                        expl_before += 1
        elif r == "toolResult":
            nm, a, b = calls.get(m.get("toolCallId"), ("?", {}, "toolother"))
            n = content_bytes(m.get("content", []))
            dumps.append(
                (
                    n,
                    nm,
                    str(a.get("command", a.get("path", a.get("pattern", ""))))[:110],
                )
            )
            if b == "test":
                tests.append(n)
            if isinstance(b, tuple):
                pend.append((b[1], n))
            else:
                s["tr_" + b] += n
    for p, n in pend:
        s[
            "tr_code_read_edited"
            if os.path.normpath(p) in edited
            else "tr_code_read_other"
        ] += n
    s["total"] = sum(v for k, v in s.items() if k != "total")
    return name, s, tests, expl_before, dumps


def main():
    ap = argparse.ArgumentParser(
        description=(
            "Quantify SEAMS seam context composition from pi session transcripts. "
            "Session dirs are supplied on argv (no baked-in paths)."
        )
    )
    ap.add_argument(
        "session_dirs",
        nargs="+",
        help="one or more pi session transcript directories to scan",
    )
    args = ap.parse_args()
    sess_dirs = [os.path.expanduser(d) for d in args.session_dirs]

    groups = {"impl": [], "plan": []}
    for d in sess_dirs:
        for f in sorted(glob.glob(d + "/*.jsonl")):
            name = session_name(f)
            if not name:
                continue
            n = name.lower()
            if re.search(r"implement|slot c\d", n):
                groups["impl"].append(f)
            elif re.search(r"\bplan\b", n) and not re.search(
                r"review|amend|apply|ship", n
            ):
                groups["plan"].append(f)

    KEYS = [
        "tr_artifact",
        "tr_code_read_edited",
        "tr_code_read_other",
        "tr_search",
        "tr_test",
        "tr_git",
        "tr_seams_cli",
        "tr_bash_other",
        "tr_editres",
        "tr_subagent",
        "tr_toolother",
        "user",
        "asst",
        "think",
        "callargs",
    ]
    for g, label in (("impl", "SEAM-IMPLEMENTER"), ("plan", "SEAM-PLANNER")):
        print(f"\n===== {label} ({len(groups[g])} sessions) =====")
        agg = Counter()
        alltests = []
        allexpl = 0
        alldumps = []
        print(
            f"{'session name':32} {'KB':>6} {'artif%':>6} {'rdEdit%':>7} {'rdOth%':>6} "
            f"{'srch%':>6} {'test%':>6} {'git%':>5} {'seams%':>6} {'#t':>3} {'exp<e':>5}"
        )
        for f in groups[g]:
            name, s, tests, eb, dumps = analyze(f)
            t = s["total"] or 1
            print(
                f"{(name or '')[:32]:32} {t / 1024:6.0f} {pct(s['tr_artifact'], t):>6} "
                f"{pct(s['tr_code_read_edited'], t):>7} {pct(s['tr_code_read_other'], t):>6} "
                f"{pct(s['tr_search'], t):>6} {pct(s['tr_test'], t):>6} {pct(s['tr_git'], t):>5} "
                f"{pct(s['tr_seams_cli'], t):>6} {len(tests):3d} {eb:5d}"
            )
            agg.update(s)
            alltests += tests
            allexpl += eb
            alldumps += [(n_, nm_, de, name) for n_, nm_, de in dumps]
        t = agg["total"] or 1  # argv-supplied dirs may be empty; avoid /0
        print(f"AGGREGATE: {t / 1024:.0f} KB (~{t / 4 / 1000:.0f}k tokens)")
        for k in KEYS:
            print(f"  {k:22} {agg[k] / 1024:8.0f} KB  {100 * agg[k] / t:5.1f}%")
        if alltests:
            st = sorted(alltests)
            print(
                f"  test runs n={len(alltests)} min={st[0]} med={statistics.median(st):.0f} "
                f"p90={st[int(len(st) * 0.9)]} max={st[-1]}; exploration rounds before first edit={allexpl}"
            )
        alldumps.sort(reverse=True)
        print("  top single dumps:")
        for n_, nm_, de, sess in alldumps[:8]:
            print(f"    {n_ / 1024:6.1f} KB [{nm_}] ({sess}) {de}")


if __name__ == "__main__":
    main()
