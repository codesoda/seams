#!/usr/bin/env python3
"""Fail-closed completeness/integrity gate before model judging.

Emits mechanical validation JSON only. It never emits scores or judge-shaped data.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    config_path = Path(args.config).resolve()
    config = json.loads(config_path.read_text())
    experiment = config_path.parent
    results = experiment / "results"
    output = Path(args.output).resolve()
    if output != (results / "prejudge-validation.json").resolve():
        raise SystemExit("prejudge output must be this experiment's results/prejudge-validation.json")

    expected = []
    number = 0
    for task in config["tasks"]:
        for sample in range(1, config["samplesPerCell"] + 1):
            for _variant in config["variants"]:
                number += 1
                expected.append((f"candidate-{number}", task["id"], sample))

    errors: list[str] = []
    records = []
    for candidate, task, sample in expected:
        blind = results / "blind" / f"{candidate}.md"
        sidecar = results / "blind" / f"{candidate}.meta.json"
        audit_path = results / "audit" / f"{candidate}.json"
        workspace = results / "workspaces" / candidate
        for path in (blind, sidecar, audit_path, workspace / ".bakeoff-fixture.json"):
            if not path.exists():
                errors.append(f"missing {path.relative_to(experiment)}")
        if errors and not all(path.exists() for path in (blind, sidecar, audit_path, workspace / ".bakeoff-fixture.json")):
            continue
        try:
            timing = json.loads(sidecar.read_text())
            audit = json.loads(audit_path.read_text())
            fixture = json.loads((workspace / ".bakeoff-fixture.json").read_text())
        except (json.JSONDecodeError, OSError) as exc:
            errors.append(f"{candidate}: invalid JSON: {exc}")
            continue
        if not isinstance(timing.get("started_epoch"), int) or not isinstance(timing.get("finished_epoch"), int):
            errors.append(f"{candidate}: invalid timing sidecar")
        elif timing["finished_epoch"] < timing["started_epoch"]:
            errors.append(f"{candidate}: negative timing duration")
        if audit.get("schema") != "seams.section-patch-guidance.audit.v1":
            errors.append(f"{candidate}: invalid audit schema")
        if audit.get("candidate") != candidate or audit.get("task") != task:
            errors.append(f"{candidate}: audit candidate/task mismatch")
        if audit.get("blind_sha256") != sha(blind) or audit.get("final_sha256") != sha(blind):
            errors.append(f"{candidate}: blind/audit digest mismatch")
        if fixture.get("candidate") != candidate or fixture.get("task") != task:
            errors.append(f"{candidate}: workspace candidate/task mismatch")
        plan_rel = fixture.get("plan", "")
        plan = workspace / plan_rel
        if not re.fullmatch(r"\.seams/[^/]+/0001-[^/]+-plan\.md", plan_rel) or not plan.is_file():
            errors.append(f"{candidate}: bound workspace plan missing/invalid")
        elif sha(plan) != audit.get("final_sha256"):
            errors.append(f"{candidate}: workspace/final digest mismatch")
        if audit.get("fixture_sha256") != fixture.get("fixture_sha256"):
            errors.append(f"{candidate}: fixture digest mismatch")
        records.append({
            "candidate": candidate,
            "task": task,
            "sample": sample,
            "blind_sha256": audit.get("blind_sha256"),
            "audit_sha256": sha(audit_path),
            "workspace_plan_sha256": sha(plan) if plan.is_file() else None,
        })

    actual_blind = sorted(
        (path.stem for path in (results / "blind").glob("candidate-*.md")),
        key=lambda value: int(value.split("-")[1]),
    )
    expected_ids = [candidate for candidate, _, _ in expected]
    if actual_blind != expected_ids:
        errors.append("blind candidate set is not exactly the registered candidate set")

    result = {
        "schema": "seams.section-patch-guidance.prejudge.v1",
        "ok": not errors,
        "expected_candidates": len(expected),
        "validated_candidates": len(records),
        "errors": errors,
        "records": records,
        "support_scripts": {
            path.name: sha(path)
            for path in sorted((experiment / "support-scripts").glob("*"))
            if path.is_file()
        },
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    if errors:
        for error in errors:
            print(error, file=sys.stderr)
        return 1
    print(json.dumps({"ok": True, "validated_candidates": len(records)}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
