## Context

A lane agent started on a host (`coding-loop/FR-830`) ends with a report whose last line is `NAME-DONE` or `NAME-FAILED <reason>`, a pushed `lane/NAME` branch and, today, its own queue line in the host's train script. The orchestrator's waiter polls the report tails every two minutes; on a `-DONE` it wakes the orchestrator, which reviews by `lagrange-reviewer` lane mode and requeues the branch with the approvals the lane's drafts need.

## Evidence

MEASURED 2026-11-25 by lane stewardize-1125 (report `~/orch/stewardize-1125.md`, classifier `~/orch/stewardize-work/classify.pl` over 736 decision rows since 2026-11-22):

- Review rows: 0 (11-22), 0 (11-23), 1 (11-24), 21 (11-25 to 11:22 UTC). Queueing rows: 5, 2, 10, 1. The orchestrator's own count since 11-22: 21 reviews, 41 queueings.
- Done to review, 8 lanes of 2026-11-25 whose report is on this host (report mtime to the review row): diskrole 7, rstails 1, derive2 3, draftchecks 4, advwatch 4, report 2, rspgmax 4 minutes; median 4.
- The rule as applied in those rows: the 178 gate verdict green (or red only on a base finding), the report's tasks with fault and catch lines, no protected path, then "queued" or "requeued with N approvals (SP13)". Approvals are the orchestrator's under standing permission 13; they stay off the steward here.

## Decisions

### D1. The trigger is the lane record, not the report text

The lane record of `coding-loop/FR-831` has the exit code and the report path; the steward reads the report's last line from it. A lane with no record (started by hand) is not reviewed.

### D2. Command checks first, then one session

The skill's order: a red check stops before any token is spent. The session is the loop's `Reviewer` with a lane prompt (the lane's diff against the base and the changes it names), so its verdict JSON and its `unknown` retry are the loop's.

### D3. Queue means the intake prefix

The steward pushes the reviewed tip to the loop's own mirror under `land: [intake:]` (`coding-loop/FR-599`); that push is to a mirror, inside the grants of `coding-loop/FR-905`. While the host's train script still takes the queue, the steward's act is that script's `add` with the same branch and no approvals.

### D4. Approvals never ride a steward queue line

A lane whose drafts or person patches need an approval to land opens the person item and is not queued; the person or a session with a grant `to: orchestrator` approves and queues.

Owner approval: the owner approved this draft on 2026-11-25 (in chat: "Approve all 6"). Handover order of the six drafts is 1, 2, 3, 6, 4, 5, each step one day in shadow (`coding-loop/FR-497`) before its grant is written to the host policy.

## Risks / Trade-offs

- A reviewer session can pass a diff a person would block. The route table sends escalation findings to the person, and the steward's own work is refused by `Authorship`; the lane's work is not the steward's.
- A trial merge at high host load is slow; the review pass is bounded by the steward's action timeout and retried next pass.
