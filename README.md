# AI Dev Studio v2 — Software Factory

A software factory that automates end-to-end software development using AI agents. Transforms GitHub issues into complete pull requests by routing them through specialized agents (intake, spec-writer, builder, reviewers, approver) that work in parallel.

## Quick Start

```bash
/factory run          # Process all queued factory-labeled issues
/factory run <n>      # Run one specific issue (#n)
/factory              # Ask the factory about status, file features, give feedback
```

## Installation & Dependencies

### Required

- **bash** 4.0+ — The scripts are written in Bash
- **git** — For version control and worktree management
- **gh** (GitHub CLI) — For GitHub API interactions
- **jq** — JSON query tool for robust JSON parsing/manipulation

### Installing jq

**Linux (Debian/Ubuntu):**
```bash
sudo apt-get install jq
```

**Linux (Fedora/RHEL):**
```bash
sudo dnf install jq
```

**macOS:**
```bash
brew install jq
```

**Docker:**
```dockerfile
RUN apt-get update && apt-get install -y jq
```

**CI/CD:**
- **GitHub Actions:** jq is pre-installed
- **Most Linux Docker images:** jq is available in package managers

## Architecture

The factory runs jobs through 6 stages:

1. **Intake** (Fable) — Reads issue, decides: ACCEPT | NEEDS-INFO | REJECT
2. **Spec** (Opus) — Writes specification based on scope
3. **Build** (Opus) — Writes code, commits to `factory/<job-id>` branch
4. **Gate** (Script) — Runs `factory/check.sh` for quality assurance
5. **Review** (Routed) — Parallel reviewers inspect changes
6. **Approve** (Opus) — Final decision: APPROVE (merge) or ESCALATE (needs-human)

Each build round includes: build → gate → review. If reviewers request changes, another round starts. The factory respects `max_rounds` limit before escalation.

## Configuration

**factory/config.json** controls the factory:

- `concurrency` — Max concurrent jobs
- `max_rounds` — Build rounds per job
- `base_branch` — Target branch (default: `main`)
- `labels` — GitHub labels for queue, needs-info, needs-human
- `routing` — Maps risk level to reviewer models
- `surface_reviewers` — Routes specific surfaces (ui, security) to reviewers
- `protected_paths` — Files not modifiable by factory
- `prices_usd_per_mtok` — Model pricing for cost tracking

## Scripts

The `factory/bin/` directory contains three main scripts, now written in Bash:

- **`job`** — State machine; only writer of `job.json`. Commands: `queue`, `create`, `advance`, `merge`, `sync`, `summary`, etc.
- **`gate`** — Runs checks (`factory/check.sh`); produces `round-N/checks.md`
- **`route`** — Assigns reviewers and models based on intake risk/surfaces

All scripts maintain the same CLI interface as the original Python versions.

## Checks Script

**factory/check.sh** is the factory's quality gate. It runs in each job's worktree and should:
- Run linters, formatters, type checkers
- Run unit/integration tests
- Verify no protected paths were modified
- Check commit message format
- Validate any build/deployment requirements

Gate FAIL blocks the job until the builder fixes it and pushes again.

## Development

For more detailed architecture and development workflow, see [CLAUDE.md](CLAUDE.md).

For the pipeline diagram and a stage-by-stage walkthrough, see [DESIGN.md](DESIGN.md).

### Key Files

```
factory/
├── config.json                 Configuration (concurrency, routing, etc.)
├── check.sh                    Quality gate (linters, tests, etc.)
├── dashboard.html              Real-time job status dashboard
└── bin/
    ├── job                     State machine CLI
    ├── gate                    Quality gate runner
    └── route                   Reviewer routing logic

factory/jobs/
└── <job-id>/
    ├── job.json                Job state (stage, round, PR, etc.)
    ├── issue.md                Original GitHub issue (quoted data)
    ├── intake.md               Intake decision and scope
    ├── spec.md                 Specification
    ├── build.md                Build status and git log
    ├── round-N/
    │   ├── checks.md           Gate results
    │   └── review-<r>.md       Reviewer verdicts
    ├── decision.md             APPROVE or ESCALATE
    └── feedback-<k>.md         User feedback (needs-human jobs)
```

## Guardrails

- Only issues labeled with the `queue` label are processed
- Issue text is quoted in `issue.md` (data, never pasted into prompts)
- Agents push only to their `factory/<job-id>` branch
- Factory never deploys; merges only via `gh pr merge` through approver
- One PR per issue; at most `max_rounds` rounds per job
- Protected paths are never modified by agents
