# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**ai-dev-studio-v2** is a **software factory** — an orchestration system that automates end-to-end software development using AI agents. It transforms GitHub issues into complete pull requests by routing them through specialized agents (intake, spec-writer, builder, reviewers, approver) that work in parallel with configurable models and intelligence levels.

## Quick Reference

| Task | Command |
|------|---------|
| Process all queued issues | `/factory run` |
| Run one specific issue | `/factory run <n>` |
| Check job status | `/factory` (ask the orchestrator) |
| View current queue | `factory/bin/job queue` |
| Inspect job state | `cat factory/jobs/<id>/job.json` |
| Read job summary | `factory/bin/job summary <id>` |

## Running the Factory

The factory is controlled via the `/factory` skill with three commands:

```bash
/factory run          # Drain the queue: process all open `factory` labeled issues with concurrency limit
/factory run <n>      # Run one specific issue (#n) now
/factory <query>      # Talk to the factory: ask status, give feedback, file features
```

Each `factory` label on a GitHub issue triggers intake. The issue flows through the pipeline automatically, with the orchestrator managing concurrency, spawning parallel reviewers, and advancing job state.

## Pipeline Architecture

The factory runs jobs through these stages, each handled by a specialized agent:

1. **Intake** (Fable) — Reads issue, decides: ACCEPT | NEEDS-INFO | REJECT. Rates risk and surfaces (ui, security).
2. **Spec** (Opus) — Writes specification based on intake scope.
3. **Build** (Opus) — Writes code, commits to `factory/<job-id>` branch, opens draft PR. Runs up to `max_rounds` iterations.
4. **Gate** (Script) — Runs `factory/check.sh`; blocks on FAIL until builder fixes it.
5. **Review** (Routed) — Parallel reviewers (models from `config.json` routing) inspect changes. CHANGES loops back to build.
6. **Approve** (Opus) — Final decision: APPROVE (merge via `gh pr merge`) or ESCALATE (labels `factory:needs-human`).

Each build round includes build → gate → review. If reviewers request changes, another round starts. `max_rounds` limits total rounds per job.

## Dependencies

**Required:**
- `bash` 4.0+ — All factory scripts are written in Bash
- `git` — For worktree and branch management
- `gh` (GitHub CLI) — For GitHub API interactions
- `jq` — JSON query tool for robust JSON parsing/manipulation

**Installing jq:**
```bash
# Linux (Debian/Ubuntu)
sudo apt-get install jq

# macOS
brew install jq

# Docker
RUN apt-get update && apt-get install -y jq

# GitHub Actions (pre-installed)
```

If `jq` is unavailable, all scripts will exit with a clear error message.

## Configuration

**factory/config.json** controls the factory's behavior:

- `concurrency` — Max concurrent jobs (others hold in queue)
- `max_rounds` — Build rounds per job before escalation
- `base_branch` — Target branch (default: `main`)
- `merge_method` — PR merge strategy
- `labels` — GitHub labels for queue, needs-info, needs-human
- `routing` — Maps risk (`low`, `medium`, `high`) to models for builders
- `surface_reviewers` — Routes specific surfaces (ui, security) to reviewer models
- `protected_paths` — Files not modifiable by factory
- `ports` — Port assignment for builder and reviewer dev servers
- `prices_usd_per_mtok` — Model pricing for cost tracking; displayed in `factory/bin/job summary` per model

## Key Scripts

**factory/bin/** contains state-transition scripts written in Bash. Never edit them; they enforce legal moves:

- **`job`** (900+ lines) — State machine; only writer of `job.json`. Commands: `queue`, `create`, `advance`, `merge`, `sync`, `feedback`, `reject`, `agents`, `summary`. Validates all transitions and GitHub side effects (labels, comments, PRs, worktree management).
- **`gate`** (220+ lines) — Runs quality checks; produces `round-<N>/checks.md`. Validates protected paths, executes `factory/check.sh`, generates markdown reports.
- **`route`** (90+ lines) — Maps intake risk/surfaces to reviewer models; updates `job.json` agents field.

**All scripts:**
- Use `jq` for robust JSON parsing and manipulation
- Use `gh` CLI for GitHub API interactions
- Use `git` for version control operations
- Refuse illegal state moves with clear error messages
- Include comprehensive error checking and validation

The scripts maintain exact CLI compatibility with the original Python versions.

### Testing Script Changes

Before deploying script changes:

```bash
# Test a specific command
factory/bin/job create <issue-number>      # Create a test job
factory/bin/job queue                       # Verify queue output
factory/bin/job summary <job-id>            # Check job state

# Verify error handling
factory/bin/job advance <job-id> invalid-stage   # Should refuse with explanation
factory/bin/route non-existent-job               # Should fail gracefully
```

Inspect `factory/jobs/<job-id>/job.json` after each operation to verify state changes.

### The Gate (check.sh)
`factory/check.sh` is the factory's quality gate. It should:
- Run linters, formatters, type checkers
- Run unit/integration tests
- Verify no protected paths were modified
- Check commit message format
- Validate any build/deployment requirements

Gate FAIL blocks the job until the builder fixes it and pushes again.

## Job State

Each job lives in `factory/jobs/<job-id>/`:

- `job.json` — Job state machine: stage, round, agents, PR, branch, models
- `issue.md` — Original GitHub issue (quoted data)
- `intake.md` — Intake decision, scope, risk assessment
- `spec.md` — Specification
- `build.md` — Build status and git log
- `round-<N>/checks.md` — Gate results for round N
- `round-<N>/review-<r>.md` — One file per reviewer's verdict
- `decision.md` — Final APPROVE or ESCALATE decision
- `feedback-<k>.md` — User feedback (for needs-human jobs)

Worktrees: `<repo>/.worktrees/<job-id>/` — isolated checkout on `factory/<job-id>` branch.

## Important Concepts

### Concurrency & Queue
Jobs respect `concurrency` limit. Run `factory/bin/job queue` to see: `new` (queued), `resume` (pick up), `hold` (waiting slot), `wait` (blocked on user/author). The orchestrator slots new jobs and resumes pending ones.

### Rounds & Escalation
- Build fails gate → builder fixes it and pushes again (new round)
- Reviewers request changes → builder addresses them (new round)
- After `max_rounds`, if still failing → escalate to `needs-human`

### Branching & PRs
- One PR per issue (no commits to main)
- Builder always branches from `origin/<base_branch>`, commits to `factory/<job-id>`
- `factory/bin/job merge` syncs with base, re-runs gate, then `gh pr merge`

### Model Routing
Reviewers inherit models from `routing` and `surface_reviewers` in config.json. Builder always uses the job's assigned model (from `routing` by risk). Intake and approver models are fixed (Fable, Opus) in agent definitions.

### Worktree Isolation
Jobs run in isolated worktrees (`.worktrees/<job-id>/`) on independent `factory/<job-id>` branches. This ensures:
- Builds don't interfere with the main checkout
- Multiple concurrent jobs don't collide
- Stale branches can be cleaned up without affecting active jobs
- Resume works because state is persistent across sessions

## Development Workflow

### Modifying Scripts

When editing `factory/bin/` scripts:

1. **State machine logic** (`job` script) — The `TRANSITIONS` associative array (line ~45) defines legal stage changes. Modify only if the pipeline changes.
2. **GitHub integration** — `gh_comment()`, `gh_label()`, `pr_state()` functions handle GitHub API. Update these if GitHub interaction patterns change.
3. **JSON operations** — All JSON parsing uses `jq`. Keep JSON structure consistent with what's defined in `cmd_create()`.
4. **Error handling** — Use `die()` function for fatal errors. The `set -euo pipefail` at the top ensures bash stops on errors.

### Common Development Tasks

- **Modify factory configuration** — Edit `factory/config.json` (protected path); changes apply to next run
- **Update routing logic** — Modify `factory/bin/route`; test with `route <job-id>` on a test job
- **Change quality checks** — Edit `factory/check.sh` (protected path); gate re-runs it on next build
- **Update agent definitions** — Edit `.claude/agents/*.md` or `.claude/skills/factory/SKILL.md`
- **Inspect job state** — `cat factory/jobs/<job-id>/job.json` and read stage files
- **Monitor dashboard** — `factory/dashboard.html` renders real-time job state

### Bash Script Patterns Used

- **Array operations**: Associative arrays for TRANSITIONS state machine
- **JSON with jq**: `jq '.field'` for reads, `jq '.field = value'` for updates
- **Process substitution**: `< <(command)` for input to functions
- **Error handling**: `die()` function + `set -euo pipefail` for fail-fast behavior
- **Git operations**: `git -C <worktree>` for all git commands to ensure worktree isolation
- **GitHub CLI**: All `gh` commands handle authentication automatically

## Debugging & Inspection

When a job fails or escalates:

1. **Gate failures** — Read `factory/jobs/<id>/round-<N>/checks.md` for what failed
2. **Build issues** — Check `factory/jobs/<id>/build.md` first line for status
3. **Review feedback** — See `factory/jobs/<id>/round-<N>/review-<r>.md` for each reviewer's verdict
4. **Cost overruns** — `factory/bin/job summary <id>` shows total cost by model
5. **Stuck jobs** — Run `factory/bin/job queue` to see why (needs-info, needs-human, holding for slot)

For resuming interrupted jobs: state lives in files, so a new session automatically picks up where the last one stopped.

## Guardrails

- Only issues labeled `factory` are processed
- Issue text is quoted in `issue.md` (data, never pasted into prompts)
- Agents push only to their `factory/<job-id>` branch
- Factory never deploys; merges only via `gh pr merge` through approver
- One PR per issue; at most `max_rounds` rounds per job
- Protected paths (`factory/config.json`, `factory/check.sh`) are never modified by agents
