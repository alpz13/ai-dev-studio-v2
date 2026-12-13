# Factory Production Readiness Checklist

## 1. Configuration & Setup ✓ (Likely Done)
- [ ] `factory/config.json` has correct:
  - `base_branch` matches repo default
  - `merge_method` allowed by GitHub
  - `concurrency` appropriate for team size
  - `max_rounds` reasonable (3 is good)
  - `protected_paths` includes factory files only
  - Model routing configured for your team's needs
  - Pricing accurate for cost tracking

- [ ] `.gitignore` has:
  ```
  /factory/jobs/
  /.worktrees/
  ```

- [ ] GitHub labels created (from INSTALL.md):
  ```bash
  gh label create factory --color 5319E7 --description "Build this with the software factory"
  gh label create factory:needs-info --color FBCA04 --description "The factory asked the author a question"
  gh label create factory:needs-human --color D93F0B --description "The factory needs a human decision on the PR"
  gh label create factory:pr-ready --color 28A745 --description "PR is ready for review by human"
  gh label create factory:reviewed --color E83E8C --description "Factory has reviewed this PR"
  ```

## 2. Scripts & Gates ✓
- [ ] `factory/checks.sh` is executable and contains:
  - [ ] Install dependencies
  - [ ] Lint checks
  - [ ] Type checking
  - [ ] Tests
  - [ ] Build validation
  - [ ] Protected path check
  - [ ] Returns 0 on success, non-zero on failure

- [ ] Test gate locally:
  ```bash
  bash factory/checks.sh
  ```
  Should exit 0 if healthy

- [ ] Verify scripts are executable:
  ```bash
  ls -la factory/bin/job factory/bin/gate factory/bin/route
  ```

## 3. Agents & Models
- [ ] Agent definitions (`.claude/agents/*.md`) match your stack:
  - [ ] `intake.md` - Updated project description in **Decide** section
  - [ ] `reviewer-code.md` - Tailored to your code hotspots
  - [ ] `reviewer-security.md` - Your auth, data access, webhooks
  - [ ] `reviewer-ui.md` - Your design system & shared components
  - [ ] `reviewer-ux.md` - Your user personas
  - [ ] `approver.md` - What humans must always see

- [ ] Models in `config.json` routing are available:
  - [ ] `fable`, `sonnet`, `opus`, or `haiku` per your plan

## 4. Dashboard & Monitoring
- [ ] Dashboard renders correctly:
  ```bash
  cd factory && python3 -m http.server 8000
  # Visit http://localhost:8000/dashboard-v2.html
  ```

- [ ] Dashboard features work:
  - [ ] Cards display all jobs
  - [ ] Click card → drawer opens
  - [ ] File list shows all .md files
  - [ ] Click file → content renders (markdown parsed)
  - [ ] ESC closes drawer
  - [ ] Queue status shows waiting items
  - [ ] Queue items clickable → drawer opens
  - [ ] Stats (Running, Waiting, Cost) update

## 5. Error Recovery & State Management
- [ ] Job state persists across restarts:
  - [ ] `factory/jobs/<id>/job.json` saves all state
  - [ ] Resume works: `/factory run` picks up interrupted jobs
  
- [ ] Test resume scenario:
  - [ ] Start a job with `/factory run <n>`
  - [ ] Kill the session mid-build
  - [ ] Run `/factory run` again
  - [ ] Job resumes from where it left off

- [ ] Worktree cleanup:
  - [ ] Old jobs don't clutter `.worktrees/`
  - [ ] Stale branches deletable without breaking active jobs

## 6. Concurrent Jobs & Queue Management
- [ ] Test concurrency = 2:
  - [ ] Label 3 issues `factory`
  - [ ] Run `/factory run`
  - [ ] Verify only 2 run; 1 waits
  - [ ] Verify correct order

- [ ] Verify `factory/bin/job queue` output:
  ```bash
  factory/bin/job queue
  ```
  Should show: `action  issue  job  stage  note`

## 7. Cost Tracking
- [ ] Pricing in `config.json` is accurate:
  ```bash
  factory/bin/job summary <job-id> | grep cost
  ```
  
- [ ] Dashboard shows total cost across all jobs

## 8. Protected Paths
- [ ] Test that factory files cannot be modified:
  - [ ] Builder won't commit changes to `factory/checks.sh`
  - [ ] Builder won't commit changes to `factory/config.json`
  - [ ] Gate rejects if protected paths modified

## 9. GitHub Integration
- [ ] PR creation works:
  - [ ] Builder creates PR on job branch
  - [ ] PR title is "Closes #<issue>"
  - [ ] Draft PRs show "(Draft)" in title

- [ ] Labels applied correctly:
  - [ ] `factory:pr-ready` when escalated to needs-human
  - [ ] `factory:reviewed` when merged
  - [ ] `factory:needs-human` on issue

- [ ] Approver can merge:
  - [ ] `gh pr merge` succeeds
  - [ ] Branch deleted after merge
  - [ ] Issue closed after merge

## 10. Documentation
- [ ] `AGENTS.md` or `CLAUDE.md` includes:
  - [ ] How to set up fresh checkout
  - [ ] How to run dev server + port
  - [ ] Validation commands (match `factory/checks.sh`)
  - [ ] Factory section explaining `/factory run`

- [ ] `.gitignore` documented in `CLAUDE.md`

- [ ] Developers know:
  - [ ] How to label issues `factory`
  - [ ] How to give feedback via `/factory <text>`
  - [ ] How to see job status in dashboard

## 11. First Run Test
- [ ] Small test issue:
  ```bash
  gh issue create --label factory --title "test: hello factory" --body "Make a simple change to prove the system works"
  factory/bin/job queue    # Should show it
  /factory run             # From Claude Code, in project root
  ```

- [ ] Watch job through all stages:
  - [ ] Intake decides ACCEPT
  - [ ] Spec written
  - [ ] Builder commits
  - [ ] Gate passes
  - [ ] Reviewers approve
  - [ ] Approver merges
  - [ ] Dashboard shows merged ✨

## 12. Edge Cases & Recovery
- [ ] What happens if:
  - [ ] Gate fails? → Builder gets log, can fix and re-push
  - [ ] Reviewer says CHANGES? → Builder addresses, gate re-runs
  - [ ] Author doesn't reply to needs-info? → Job stays open, human can bump
  - [ ] Merge conflicts? → Factory stops, human resolves
  - [ ] GitHub is down? → Factory waits gracefully (no crashes)

- [ ] Cleanup:
  - [ ] Can delete `factory/jobs/<old-id>` to remove old jobs
  - [ ] Can clean `.worktrees/` of merged branches
  - [ ] Dashboard stays responsive even with 100+ old jobs

## 13. Performance Baseline
- [ ] Dashboard loads in < 2s
- [ ] Drawer opens in < 500ms
- [ ] Markdown renders instantly
- [ ] Queue updates every 2s (no lag)
- [ ] Can handle 10+ concurrent job state files

## 14. Operational Runbook
Create a simple operations guide for your team:
- [ ] How to check if factory is healthy: `factory/bin/job queue`
- [ ] How to see job details: Dashboard + click card
- [ ] How to merge a PR: Merge on GitHub or give feedback via `/factory`
- [ ] How to troubleshoot: Check job.json, read decision.md, see build.md
- [ ] How to restart stuck job: `factory/bin/job reject <id>` with reason, re-label

---

## Sign-Off
Once all checked, factory is **production ready**. 

**Before merging to main:**
- [ ] All checklists complete
- [ ] At least one full end-to-end test successful
- [ ] Team has read the operations runbook
- [ ] Dashboard URL documented (e.g., `cd factory && python3 -m http.server`)
