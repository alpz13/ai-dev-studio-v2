# Factory Pipeline Design

This document describes the factory pipeline: how a GitHub issue carrying the `factory` label becomes a merged pull request. It shows every stage a job can reach, who runs each one, the file each stage leaves behind in the job folder, and the loop-backs and exits a job can take. The nodes and arrows below are exactly the legal stage moves declared by the `TRANSITIONS` table in `factory/bin/job`, which is the only place stage changes are enforced.

## Pipeline Diagram

```mermaid
flowchart TD
    issue(["GitHub issue carrying the factory label"]) --> intake

    intake["intake - read the issue, scope it, rate risk and surfaces"]
    needs_info["needs-info - waiting on the issue author"]
    rejected["rejected - terminal, no pull request"]
    spec["spec - turn the accepted scope into a specification"]
    build["build - commit code on the job branch, open a draft pull request"]
    gate["gate - run the repo checks script inside the job worktree"]
    review["review - routed reviewers judge the branch in parallel"]
    approve["approve - final APPROVE or ESCALATE decision"]
    merging["merging - sync with base, re-run checks, merge the pull request"]
    needs_human["needs-human - a human decides what happens next"]
    merged(["Merged pull request on the base branch"])

    intake -->|"ACCEPT"| spec
    intake -->|"NEEDS-INFO, question for the author"| needs_info
    intake -->|"REJECT, out of scope"| rejected
    needs_info -->|"author answered, re-run intake"| intake
    needs_info -->|"no answer, drop the job"| rejected
    spec -->|"spec.md written"| build
    build -->|"branch pushed"| gate
    build -->|"escalation, builder reported BLOCKED"| needs_human
    gate -->|"checks PASS"| review
    gate -->|"checks FAIL, builder fixes it in a new round"| build
    gate -->|"escalation, max_rounds exceeded"| needs_human
    review -->|"every reviewer returned PASS"| approve
    review -->|"CHANGES requested, new round"| build
    review -->|"escalation, max_rounds exceeded"| needs_human
    approve -->|"APPROVE"| merging
    approve -->|"ESCALATE"| needs_human
    merging -->|"escalation, merge or re-run of checks failed"| needs_human
    needs_human -->|"human feedback, build again"| build
    needs_human -->|"human drops the job"| rejected
    merging -->|"gh pr merge succeeded"| merged
```

## Stages

Every stage writes its result into that job's own folder under `factory/jobs/`, named after the job id, so an interrupted run resumes from disk rather than from memory.

- **intake** — Fable reads the quoted issue in `issue.md` and decides ACCEPT, NEEDS-INFO or REJECT, rating risk and surfaces so that `factory/bin/route` can pick reviewer models from `factory/config.json`. Writes `intake.md`.
- **spec** — Opus turns the accepted scope into requirements and acceptance criteria. Writes `spec.md`.
- **build** — the model that `routing` assigns for the job's risk writes the code, commits to the job branch and opens a draft pull request. Writes `build.md`.
- **gate** — a script, `factory/bin/gate`, runs `factory/check.sh` inside the job worktree and refuses any change to a path listed in `protected_paths`. Writes `round-<N>/checks.md`.
- **review** — the reviewers routed by risk and surface inspect the branch in parallel and return PASS or CHANGES. Each one writes its own `round-<N>/review-<r>.md`.
- **approve** — Opus reads the reviews and either approves the merge or escalates the job. Writes `decision.md`.
- **merging** — a script step: the `merge` command of `factory/bin/job` syncs the branch with the base, re-runs the checks and merges with `gh pr merge`, leaving the job in the terminal `merged` state.
- **needs-info** — waiting state owned by intake: the issue author has to answer before the job can move on. The job returns to `intake` once they do.
- **needs-human** — waiting state any stage can escalate to. A human answers in `feedback-<k>.md`, which sends the job back to `build`, or drops it to `rejected`.
- **rejected** — terminal state: the job ends without a pull request.

## Rounds and Escalation

One round is `build` followed by `gate` followed by `review`. A round restarts the build when the gate reports FAIL or when a reviewer returns CHANGES, and the builder addresses the failing checks or the review findings before pushing again.

`max_rounds` in `factory/config.json` bounds how many rounds a job gets. When a job would need another round beyond that limit, it escalates to `needs-human` instead: the issue gets the `factory:needs-human` label and the job waits for a human. The approver escalates the same way when the reviews do not justify a merge.

## Source of Truth

The diagram mirrors `factory/bin/job`, not the other way round. When the pipeline changes, the `TRANSITIONS` table in that script changes first — it validates every stage move and refuses the illegal ones — and this document follows it. The prose stage owners follow the agent definitions and the `routing` and `surface_reviewers` maps in `factory/config.json`.
