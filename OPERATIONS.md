# Factory Operations Guide

Operational procedures for the AI Dev Studio software factory.

## State Management

### Understanding Job State

All job state lives in `factory/jobs/<job-id>/`:
- **job.json** — Current job state (stage, round, PR, models, cost)
- **intake.md** — Intake decision and scope
- **spec.md** — Acceptance criteria
- **build.md** — Build status and git log
- **round-N/checks.md** — Gate results for round N
- **round-N/review-*.md** — Reviewer verdicts (code, ui, ux, security)
- **decision.md** — Final APPROVE or ESCALATE decision
- **feedback-N.md** — User feedback (for escalated jobs)

Worktrees are isolated: `.worktrees/<job-id>/` on branch `factory/<job-id>`.

**State lives in files, not in memory** — A new session picks up exactly where the last one stopped.

## Failure Scenarios & Recovery

### Job Stuck at Stage X

**Symptom:** Queue shows `resume stage-name` but job never progresses.

**Diagnosis:**
```bash
cat factory/jobs/<job-id>/job.json | jq '{id, stage, round}'
cat factory/jobs/<job-id>/build.md | head -1          # For build stage
cat factory/jobs/<job-id>/round-*/checks.md | head -1 # For gate failures
```

**Common causes:**
1. **Agent crashed** — Look for `STATUS: BLOCKED` in relevant .md file
2. **Gate failed** — Read `round-N/checks.md` for failure reason
3. **Reviewer blocked** — Check `round-N/review-*.md`
4. **Corrupted job.json** — See "Windows Line Endings" below

### Windows Line Ending Issues

**Symptom:** jq parse errors, scripts fail with "Cannot index string"

**Root cause:** Windows line endings (\r\n) corrupt JSON parsing

**Fix:**
```bash
dos2unix factory/jobs/*/job.json        # If dos2unix available
# OR
for f in factory/jobs/*/job.json; do
  tr -d '\r' < "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done
```

### Resuming After Crash

The factory is stateless and resumable:

```bash
# See what's pending
bash factory/bin/job queue

# Resume where it stopped
/factory run

# Or resume one job
/factory run <issue-number>
```

The queue shows action: `resume` (pick up), `new` (start intake), `hold` (waiting slot), `wait` (needs human), `skip` (done).

### Manual Job Intervention

#### Reject a job (move to done)
```bash
bash factory/bin/job reject <issue-number> <<'EOF'
Reason for rejection (posted to issue)
EOF
```

#### Give feedback on escalated job
```bash
bash factory/bin/job feedback <issue-number> <<'EOF'
Your feedback (addresses reviewers' VERDICT: CHANGES)
EOF
```
Job returns to build stage with fresh round budget.

#### Manually merge a job
```bash
# If PR is ready and you merge manually on GitHub:
bash factory/bin/job queue    # Will show 'resume merged'
/factory run <issue-number>   # Advances to done
```

## Monitoring

### Dashboard
- **factory/dashboard.html** — Live job queue (reload to refresh)
- Shows stage, round, PR, reviewers, cost per job
- Color coding: green=PASS, orange=CHANGES, red=BLOCKED, blue=in-progress

### Cost Tracking
```bash
bash factory/bin/job summary <job-id> | grep cost
```

Shows cost breakdown by model and stage.

### Queue Status
```bash
bash factory/bin/job queue
```

Output: `action issue job stage note`
- `new` — Hasn't started (waiting intake)
- `resume` — Resuming from stage
- `hold` — Waiting for concurrency slot
- `wait` — Waiting for human (needs-info or needs-human)
- `skip` — Finished (merged, rejected, needs-info, needs-human)

## Configuration

**factory/config.json** controls behavior:

| Field | Purpose | Production Value |
|-------|---------|------------------|
| `concurrency` | Max concurrent jobs | 3-5 (adjust for capacity) |
| `max_rounds` | Build loops per job | 3 (prevents infinite loops) |
| `base_branch` | PR target | `main` or `master` |
| `merge_method` | How PRs merge | `merge` or `squash` |
| `model_fallbacks` | Model retry order | Configured per model |
| `protected_paths` | Unmodifiable files | `factory/checks.sh`, `factory/config.json` |

Protected paths are enforced:
- Agents cannot modify them
- Gate validates they're untouched
- Config.json is protected to prevent accidents

## Maintenance

### Cleanup
```bash
# Remove finished job state (after verified merged/rejected)
rm -rf factory/jobs/<job-id>

# Clean worktrees
git worktree prune

# List worktrees
git worktree list
```

### Backups
Job state is temporary runtime data. **Back it up only if:**
- Waiting on human feedback (needs-info, needs-human state)
- Job has significant cost/progress and you want to preserve it

```bash
tar czf factory-jobs-backup.tar.gz factory/jobs/
```

### Health Check
```bash
# Verify all dependencies are available
for cmd in bash git gh jq; do
  command -v $cmd > /dev/null && echo "✓ $cmd" || echo "✗ $cmd MISSING"
done

# Test factory/checks.sh
bash factory/checks.sh .
```

## Troubleshooting

### "No such file or directory" in gate
Usually a worktree path issue. Verify:
```bash
ls -la .worktrees/<job-id>/
git worktree list
```

### Model rate limits
If agents fail with model credits/quota error:
1. Factory automatically retries with fallback models (see `config.json` `model_fallbacks`)
2. If all fallbacks exhausted, job escalates to needs-human
3. Feedback can retry with fresh budget or switch models in config

### GitHub API rate limits
`gh` CLI handles authentication. Rate limits are ~5000/hour per token.

If hitting limits:
- Wait 1 hour for window to reset
- Or use different GitHub account token: `gh auth login`

### "Protected path modified"
Gate will FAIL if someone tries to modify `factory/checks.sh` or `factory/config.json`.
This is intentional — config changes should go through code review normally.

## Emergency Procedures

### Abort a running job
```bash
# Stop the agent (via Claude session)
# Job stays at current stage

# To revert to previous stage
bash factory/bin/job advance <job-id> <previous-stage>

# To move to needs-human for manual review
bash factory/bin/job advance <job-id> needs-human
```

### Reset a corrupted job
```bash
# Remove corrupted state
rm -rf factory/jobs/<job-id>
git worktree remove .worktrees/<job-id> --force

# Recreate from issue
bash factory/bin/job create <issue-number>

# Start over at intake
/factory run <issue-number>
```

### Pause factory
Edit `config.json`, set `concurrency: 0`. Queue will hold all jobs.

```json
{ "concurrency": 0, ... }
```

New jobs won't start. Resume by setting `concurrency` back to desired level.

## Support

For factory issues or improvements, file a GitHub issue with label `factory` and ask the factory:

```
/factory <your question or feedback>
```
