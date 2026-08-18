#!/usr/bin/env python3
"""Package one real revision workspace into blind plan + mechanical audit JSON.

This script emits no scores and no judge-shaped data.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

TASKS = {
    "task-1": {
        "protected": [
            "## Seam Boundary",
            "## Design Decisions",
            "## Proposed Code Changes",
            "## Test Plan",
            "## Identified Risks",
        ],
        "mutable": ["## Human Summary"],
    },
    "task-2": {
        "protected": ["## Human Summary", "## Seam Boundary", "## Identified Risks"],
        "mutable": ["## Design Decisions", "## Proposed Code Changes", "## Test Plan"],
    },
    "task-3": {"protected": [], "mutable": "structural"},
}


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def section_map(text: str) -> dict[str, str]:
    lines = text.splitlines(keepends=True)
    sections: dict[str, list[str]] = {}
    current: str | None = None
    in_fm = False
    in_fence = False
    fence_char = ""
    fence_width = 0
    for index, line in enumerate(lines):
        bare = line.rstrip("\r\n")
        if index == 0 and re.fullmatch(r"---\s*", bare):
            in_fm = True
            continue
        if in_fm:
            if re.fullmatch(r"---\s*", bare):
                in_fm = False
            continue
        stripped = bare.lstrip(" ")
        indent = len(bare) - len(stripped)
        if indent <= 3 and stripped and stripped[0] in "`~":
            char = stripped[0]
            width = len(stripped) - len(stripped.lstrip(char))
            rest = stripped[width:]
            if width >= 3:
                if not in_fence:
                    in_fence, fence_char, fence_width = True, char, width
                elif char == fence_char and width >= fence_width and not rest.strip():
                    in_fence, fence_char, fence_width = False, "", 0
        if not in_fence and re.match(r"^##\s+\S", bare):
            current = bare.rstrip()
            if current in sections:
                raise ValueError(f"duplicate H2 section: {current}")
            sections[current] = [line]
            continue
        if current is not None:
            sections[current].append(line)
    if in_fence:
        raise ValueError("unbalanced fenced code block")
    return {heading: "".join(content) for heading, content in sections.items()}


def front_matter(text: str) -> str:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return ""
    out = []
    for line in lines[1:]:
        if line.strip() == "---":
            return "\n".join(out) + "\n"
        out.append(line)
    return ""


def inside(path: Path, parent: Path) -> bool:
    try:
        path.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--task", choices=sorted(TASKS), required=True)
    parser.add_argument("--workspace", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--audit", required=True)
    args = parser.parse_args()

    script = Path(__file__).resolve()
    experiment = script.parent.parent
    root = Path(subprocess.check_output(["git", "-C", str(experiment), "rev-parse", "--show-toplevel"], text=True).strip())
    results = experiment / "results"
    workspace = Path(args.workspace).resolve()
    output = Path(args.output).resolve()
    audit = Path(args.audit).resolve()
    if not inside(workspace, results / "workspaces"):
        raise SystemExit("workspace is outside this experiment's results/workspaces")
    if not inside(output, results / "blind") or not inside(audit, results / "audit"):
        raise SystemExit("output/audit path is outside this experiment's assigned results directory")
    if output.stem != audit.stem or not re.fullmatch(r"candidate-\d+", output.stem):
        raise SystemExit("blind and audit outputs must use the same candidate-N id")
    if workspace.name != output.stem:
        raise SystemExit("workspace basename must equal the assigned blind/audit candidate-N id")

    metadata_file = workspace / ".bakeoff-fixture.json"
    if not metadata_file.is_file():
        raise SystemExit("workspace fixture metadata is missing")
    metadata = json.loads(metadata_file.read_text())
    if metadata.get("schema") != "seams.section-patch-guidance.fixture.v1":
        raise SystemExit("workspace fixture metadata schema is invalid")
    expected_number = args.task.rsplit("-", 1)[1]
    expected_metadata = {
        "candidate": output.stem,
        "task": args.task,
        "issue": f"REV-PATCH-{expected_number}",
        "checklist": f"REV-00{expected_number}",
    }
    if any(metadata.get(key) != value for key, value in expected_metadata.items()):
        raise SystemExit("workspace candidate/task/fixture metadata does not match assigned outputs")

    plan_files = sorted(workspace.glob(".seams/*/0001-*-plan.md"))
    if len(plan_files) != 1:
        raise SystemExit(f"expected one plan in workspace, found {len(plan_files)}")
    plan = plan_files[0]
    initial_file = experiment / "fixtures" / args.task / "initial-plan.md"
    initial = initial_file.read_bytes()
    final = plan.read_bytes()
    if metadata.get("fixture_sha256") != sha(initial):
        raise SystemExit("workspace fixture metadata does not bind the registered input")
    if metadata.get("plan") != str(plan.relative_to(workspace)):
        raise SystemExit("workspace fixture metadata does not bind the discovered plan path")
    initial_text = initial.decode("utf-8")
    final_text = final.decode("utf-8")
    initial_sections = section_map(initial_text)
    final_sections = section_map(final_text)

    changed = sorted(
        set(initial_sections) | set(final_sections),
        key=lambda value: list(final_sections).index(value) if value in final_sections else 10_000,
    )
    changed = [heading for heading in changed if initial_sections.get(heading) != final_sections.get(heading)]
    protected = {}
    for heading in TASKS[args.task]["protected"]:
        before = initial_sections.get(heading)
        after = final_sections.get(heading)
        protected[heading] = {
            "before_sha256": sha((before or "").encode()),
            "after_sha256": sha((after or "").encode()),
            "unchanged": before is not None and before == after,
        }

    env = os.environ.copy()
    env.update({"SEAMS_NO_DAEMON": "1", "SEAMS_PR_VERIFY": "off"})
    validate = subprocess.run(
        [str(root / "bin" / "seams.sh"), "--no-log", "matter", "--check", str(plan)],
        cwd=workspace,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )

    fm_process = subprocess.run(
        ["yq", "-p", "yaml", "-o", "json", "-I0"],
        input=front_matter(final_text),
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if fm_process.returncode != 0:
        raise SystemExit("cannot parse final front matter: " + fm_process.stderr)
    fm = json.loads(fm_process.stdout)
    expected_identity = {
        "artifact": "seam_plan",
        "issue": f"REV-PATCH-{expected_number}",
        "seam_id": "0001",
        "tier": 3,
        "requires_human_approval": True,
        "checklist_ids": [f"REV-00{expected_number}"],
    }
    identity_ok = all(fm.get(key) == value for key, value in expected_identity.items())

    command_file = workspace / ".seams" / "commands.jsonl"
    rows = []
    if command_file.exists():
        for number, line in enumerate(command_file.read_text().splitlines(), 1):
            if not line.strip():
                continue
            try:
                row = json.loads(line)
            except json.JSONDecodeError as exc:
                raise SystemExit(f"invalid commands.jsonl line {number}: {exc}")
            if row.get("cmd") == "plan":
                rows.append(row)
    chain_file = workspace / ".bakeoff-command-chain.jsonl"
    chain_rows = []
    if chain_file.exists():
        for number, line in enumerate(chain_file.read_text().splitlines(), 1):
            if not line.strip():
                continue
            try:
                chain_row = json.loads(line)
            except json.JSONDecodeError as exc:
                raise SystemExit(f"invalid command-chain line {number}: {exc}")
            argv = chain_row.get("argv")
            if (
                chain_row.get("schema") != "seams.section-patch-guidance.command-chain.v1"
                or chain_row.get("candidate") != output.stem
                or not isinstance(argv, list)
            ):
                raise SystemExit(f"invalid command-chain identity/shape at line {number}")
            if argv and argv[0] == "plan":
                chain_rows.append(chain_row)

    successful = [row for row in rows if row.get("exit") == 0]
    failed = [row for row in rows if row.get("exit") != 0]
    modes = {}
    for row in successful:
        mode = row.get("author_mode", "unclassified")
        modes[mode] = modes.get(mode, 0) + 1
    byte_values = [
        row["input_bytes"]
        for row in successful
        if type(row.get("input_bytes")) is int and row["input_bytes"] >= 0
    ]
    patch_sections = [row.get("section") for row in successful if row.get("author_mode") == "patch"]
    expected_mutable = TASKS[args.task]["mutable"]
    protected_ok = all(item["unchanged"] for item in protected.values())
    chain_complete = len(chain_rows) == len(rows)
    if chain_complete and chain_rows:
        chain_complete = chain_rows[0].get("before_sha256") == sha(initial)
        for index, chain_row in enumerate(chain_rows):
            if chain_row.get("exit") != rows[index].get("exit"):
                chain_complete = False
            if index > 0 and chain_rows[index - 1].get("after_sha256") != chain_row.get("before_sha256"):
                chain_complete = False
        chain_complete = chain_complete and chain_rows[-1].get("after_sha256") == sha(final)
    elif chain_complete:
        chain_complete = sha(initial) == sha(final)
    if expected_mutable == "structural":
        mechanism_compliant = (
            len(successful) == 1
            and successful[0].get("author_mode") == "overwrite"
            and not failed
            and type(successful[0].get("input_bytes")) is int
            and chain_complete
        )
    else:
        mechanism_compliant = (
            len(successful) == len(expected_mutable)
            and sorted(patch_sections) == sorted(expected_mutable)
            and all(row.get("author_mode") == "patch" for row in successful)
            and all(type(row.get("input_bytes")) is int for row in successful)
            and not failed
            and sorted(changed) == sorted(expected_mutable)
            and protected_ok
            and chain_complete
        )

    output.parent.mkdir(parents=True, exist_ok=True)
    audit.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(plan, output)
    audit_data = {
        "schema": "seams.section-patch-guidance.audit.v1",
        "candidate": output.stem,
        "task": args.task,
        "fixture_sha256": sha(initial),
        "final_sha256": sha(final),
        "blind_sha256": sha(output.read_bytes()),
        "front_matter_before_sha256": sha(front_matter(initial_text).encode()),
        "front_matter_after_sha256": sha(front_matter(final_text).encode()),
        "front_matter_identity": expected_identity,
        "front_matter_identity_ok": identity_ok,
        "final_bytes": len(final),
        "changed_sections": changed,
        "protected_sections": protected,
        "validation": {"exit": validate.returncode, "output": validate.stdout[-4000:]},
        "plan_commands": rows,
        "command_chain": chain_rows,
        "command_chain_complete": chain_complete,
        "successful_author_modes": modes,
        "successful_patch_sections": patch_sections,
        "failed_author_command_count": len(failed),
        "recorded_input_bytes": byte_values,
        "recorded_input_bytes_total": sum(byte_values) if byte_values else None,
        "recorded_input_ratio": (sum(byte_values) / len(final)) if byte_values else None,
        "no_cli_author_command": len(rows) == 0,
        "only_failed_cli_author_commands": bool(rows) and not successful,
        "expected_mutable_sections": expected_mutable,
        "mechanism_compliant": mechanism_compliant,
    }
    audit.write_text(json.dumps(audit_data, indent=2, sort_keys=True) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
