# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**ai-dev-studio-v2** is a **software factory** — an orchestration system that automates end-to-end software development using AI agents. It transforms GitHub issues into complete pull requests by routing them through specialized agents (intake, spec-writer, builder, reviewers, approver) that work in parallel with configurable models and intelligence levels.

## Quick Reference

### From Claude Console
| Task | Command |
|------|---------|
| Process all queued issues | `/factory run` |
| Run one specific issue | `/factory run <n>` |
| Create a new issue | `/factory create "title" "description"` |
| Create and start issue | `/factory create-and-run "title" "description"` |
| Check status | `/factory status` |
| Give feedback | `/factory feedback <n> "your feedback"` |
| Reject a job | `/factory reject <n> "reason"` |
| Ask questions | `/factory` (talk to orchestrator) |

### From Terminal
| Task | Command |
|------|---------|
| View current queue | `factory/bin/job queue` |
| Inspect job state | `cat factory/jobs/<id>/job.json` |
| Read job summary | `factory/bin/job summary <id>` |
| View dashboard | `cd factory && python3 -m http.server 8000` or `npx http-server -p 8000` |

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

1. **Intake** (Fable-5.1) — Reads issue, decides: ACCEPT | NEEDS-INFO | REJECT. Rates risk and surfaces (ui, security).
2. **Spec** (Opus-5-5) — Writes specification based on intake scope.
3. **Build** (Routed by risk) — Writes code, commits to `factory/<job-id>` branch, opens draft PR. Model chosen from `routing` in config.json (low→Haiku, medium→Sonnet, high→Sonnet). Runs up to `max_rounds` iterations.
4. **Gate** (Script) — Runs `factory/check.sh`; blocks on FAIL until builder fixes it.
5. **Review** (Routed by surface) — Parallel reviewers (models from `surface_reviewers` in config.json) inspect changes. CHANGES loops back to build.
6. **Approve** (Opus-5-5) — Final decision: APPROVE (merge via `gh pr merge`) or ESCALATE (labels `factory:needs-human`).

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

- `concurrency` — Max concurrent jobs (others hold in queue). Current: 3
- `max_rounds` — Build rounds per job before escalation. Current: 3
- `base_branch` — Target branch to merge into. Must exist on `origin/`. Current: `master`
- `merge_method` — PR merge strategy (merge, squash, or rebase)
- `labels` — GitHub labels for factory workflow:
  - `queue` — Label for issues to process (`factory`)
  - `needs_info` — When intake has questions (`factory:needs-info`)
  - `needs_human` — When approver escalates (`factory:needs-human`)
  - `pr_ready` — When PR is ready for human review (`factory:pr-ready`)
  - `reviewed` — After factory approves and merges (`factory:reviewed`)
- `routing` — Maps risk (`low`, `medium`, `high`) to models for builders
- `surface_reviewers` — Routes specific surfaces (ui, security) to reviewer models
- `protected_paths` — Files not modifiable by factory
- `ports` — Port assignment for builder and reviewer dev servers
  - `base` — Starting port (default: 5100); builder gets base + 10*n, reviewers get base+1+n, base+2+n
  - `step` — Port increment per job number
- `model_fallbacks` — Model availability fallback chain (e.g., if Fable unavailable, try Sonnet → Opus → Haiku)
- `prices_usd_per_mtok` — Model pricing for cost tracking (Claude 5 family: Fable-5.1, Opus-5-5, Sonnet-5-5, Haiku-5-5)
  - Includes input/output rates and cache read/write costs
  - Displayed in `factory/bin/job summary` per model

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
- **Builder** — Model chosen from `routing` by intake risk assessment (low/medium/high). Falls back via `model_fallbacks` if unavailable.
- **Reviewers** — Models from `surface_reviewers` by risk surface (ui, security). Each reviewer type (code, ux, ui, security) has assigned model.
- **Fixed agents** — Intake (Fable-5.1), Spec-writer (Opus-5-5), Approver (Opus-5-5) have hardcoded models in agent definitions.
- **Fallbacks** — All agents respect `model_fallbacks` chain if primary model is unavailable.

### Worktree Isolation
Jobs run in isolated worktrees (`.worktrees/<job-id>/`) on independent `factory/<job-id>` branches. This ensures:
- Builds don't interfere with the main checkout
- Multiple concurrent jobs don't collide
- Stale branches can be cleaned up without affecting active jobs
- Resume works because state is persistent across sessions

### Label Lifecycle
GitHub labels are applied at key transitions:
- **`factory`** — Added by user to trigger intake
- **`factory:needs-info`** — Added to issue if intake asks author a question
- **`factory:pr-ready`** — Added to PR when approver escalates (needs-human stage)
- **`factory:needs-human`** — Added to issue when job moves to needs-human stage
- **`factory:reviewed`** — Added to both PR and issue after successful merge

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
- **Monitor dashboard** — `factory/dashboard-v2.html` (recommended) or `factory/dashboard.html` for real-time job state
- **View production checklist** — See `PRODUCTION_READY.md` for pre-launch verification

### Dashboard Features

**factory/dashboard-v2.html** (enhanced modern UI):
- **Board view** — 7-column pipeline showing job flow: Intake → Spec → Build → Review → Approve → Needs-human → Done
- **Job cards** — Click any card to open drawer with full job history
- **Drawer** — Shows all .md files (intake, spec, build, reviews, decisions) with parsed markdown rendering
- **Queue status panel** — Lists jobs waiting for action (needs decision or needs author reply)
  - Click any queue item to view full details in drawer
  - Shows relevant PR/Issue links
  - Color-coded by action type (red=needs decision, orange=needs author)
- **Live stats** — Running jobs, waiting items, total API cost
- **Real-time polling** — Updates every 2 seconds

Access via:
```bash
# Using Python 3 (built-in)
cd factory && python3 -m http.server 8000

# Or using Node.js (if available)
cd factory && npx http-server -p 8000
```
Then open `http://localhost:8000/dashboard-v2.html`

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

## Production Readiness

Before launching the factory to your team, verify:

**One-time setup:**
```bash
# Create GitHub labels
gh label create factory --color 5319E7 --description "Build this with the software factory"
gh label create factory:needs-info --color FBCA04 --description "The factory asked the author a question"
gh label create factory:needs-human --color D93F0B --description "The factory needs a human decision on the PR"
gh label create factory:pr-ready --color 28A745 --description "PR is ready for review by human"
gh label create factory:reviewed --color E83E8C --description "Factory has reviewed this PR"

# Verify gate works locally
bash factory/checks.sh
```

**Before first run:**
- [ ] `factory/config.json` has correct:
  - `base_branch` matches your repo's main branch
  - `concurrency` appropriate for team size
  - `routing` uses available models (Fable-5.1, Opus-5-5, Sonnet-5-5, Haiku-5-5)
  - `prices_usd_per_mtok` matches current Claude pricing
- [ ] `.gitignore` includes `/factory/jobs/` and `/.worktrees/`
- [ ] `factory/checks.sh` passes when run manually
- [ ] Dashboard loads and shows job state
- [ ] Gate is wired correctly in `factory/check.sh`

**See PRODUCTION_READY.md for a complete 14-point checklist** covering configuration, scripts, agents, dashboard, error recovery, concurrency, cost tracking, protected paths, GitHub integration, documentation, first run, edge cases, performance, and operations runbook.
