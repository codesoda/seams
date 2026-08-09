# SEAMS

**Supervised Engineering via Adversarial Model Steps**

SEAMS is an opinionated workflow for shipping complex or consequential software
changes with coding agents. A Pi coordinator turns an issue into coherent seams,
then routes each seam through scoping, planning, independent review,
implementation, recorded verification, an as-built report, GitHub handoff, and
the required human gates.

Use SEAMS when mistakes compound, evidence matters, work must survive agent
restarts, or another human needs a reviewable PR. For a typo, throwaway
prototype, or emergency mitigation, the full workflow is usually unnecessary.

## Prerequisites

- Git, Bash, and [`yq`](https://github.com/mikefarah/yq) v4
- [Pi](https://pi.dev) configured for the models used by the specialist agents
- An authenticated `gh` CLI for GitHub issue intake and PR handoff
- The `discuss` helper for master-plan and Tier 3 human review gates
- Your project's normal build and test tools

## Install

From a clone:

```bash
git clone https://github.com/codesoda/seams.git ~/projects/seams
cd ~/projects/seams
./install.sh
```

Or install the current distribution directly:

```bash
curl -fsSL https://raw.githubusercontent.com/codesoda/seams/main/install.sh | bash
```

The installer places `seams` in `~/.local/bin`. Ensure that directory is on
`PATH`, then run `seams --version`.

## Start

From a clean project checkout:

```bash
seams https://github.com/acme/my-project/issues/42
```

SEAMS fetches the issue, confirms one intake summary, offers an isolated
worktree, provisions the coordinator and specialist agents, and starts the
session. If the task is still a question, use spike mode:

```bash
seams "Why are checkout retries creating duplicate orders?"
```

Inside an existing session, run `seams` or `seams run` to resume from durable
state. `seams state` shows the exact current stage and next action;
`seams progress` shows the cross-seam rollup.

## Read Next

- [Seams 101](docs/seams-101.md) — concepts, approval tiers, and the review model
- [SEAMS in Practice](docs/seams-in-practice.md) — complete beginner guide,
  working agreement, artifact example, recovery, and process refinement
- [Running a Session](docs/running-a-session.md) — concrete coordinator flow and
  lifecycle records
- [SEAMS Process](docs/seams-process.md) — concise process contract
- [Stacked PR Standard](docs/naming-and-describing-stacked-prs.md) — human-facing
  GitHub handoff format

Run `seams help --full` for the command reference.
