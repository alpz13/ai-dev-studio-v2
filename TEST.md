```mermaid
graph TD;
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
