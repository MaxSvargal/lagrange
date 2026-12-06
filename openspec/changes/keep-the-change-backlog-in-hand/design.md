## Context

`verification/FR-1151` (approved, `limit-open-changes-and-reserve-a-hardening-share`) adds `mix gatehouse.openspec.backlog` and a ceiling file. `ArchiveReady.reasons/3` says why a change cannot be archived; `Finish.archive/3` archives in one runner commit with the product's archive steps. `Gatehouse.OpenSpec.Related` scores open changes against a text.

## Decisions

### D1. One pass, run by the steward once a day

The steward's timer already runs per repository; a `backlog` entry of the policy runs the pass once per UTC day. It reads main through the steward's checkout (`coding-loop/FR-620`).

### D2. Duplicates by name and by score

A pair is reported when the names share a leading run of three or more hyphen words, or when `Related` scores one change's proposal against the other above `pair_threshold` (default 6.0, read from the repository's openspec settings). Each pair is printed once with both scores. Stale: no commit touching the directory (`git log -1 -- DIR`) and no run row naming it for 30 days.

### D3. Archive by the loop's commit

For a change with every task ticked on main, no live loop, and no `ArchiveReady` reason, the pass calls `Finish.archive/3` in the steward's worktree and lands the commit through the repository's land queue, as a loop's archive lands. Fail closed: any error leaves the change open and lists it with the error.

### D4. The cap reads main, refuses only agents

The precommit `openspec` step counts change directories added on main that UTC day whose `.openspec.yaml` says `origin: agent`. Over the ceiling and at 10, a staged new agent draft is refused with the `Related` hits of its proposal. `origin: person` is never counted or refused.

## Risks / Trade-offs

- A lane that drafts several changes on a busy day is refused; its hand-back names the cap and the related changes, and the person may draft or raise the ceiling.

## Migration Plan

Add a `backlog` entry to the steward policy.

## Open Questions

- The cap of 10 agent drafts a day is a first value; the report's numbers after a week decide it.

## Forward review

### Related changes

- `limit-open-changes-and-reserve-a-hardening-share`: the command and ceiling this draft extends.
- `write-the-archive-index-where-a-change-is-archived`: the index the archive writes.
- `run-the-steward-wherever-the-fleet-runs-loops`: where the pass runs.

### Options

Two-way door: the report and the archive undo by a revert, the cap through its value. A separate timer for the pass: rejected, the steward's timer and policy already exist.

### Load and time budget

One `Related` scoring of each open change per day: 852 proposals, seconds.

### Complexity

O(n) related scorings per day, n open changes; name pairs by a prefix index, not O(n^2).

### Resource bounds

At most the ticked changes archived per pass; one digest item a day.

### Recursion and re-entry

An archive lands through the land queue, whose next pass sees it archived; no pass archives twice.

### Failure and degraded mode

A failed archive leaves the change open and listed.

### Security and tenancy

n/a.

### Public interface

`mix gatehouse.openspec.backlog --hygiene`; the policy's `backlog` entry; the cap's refusal.

### Observability

One digest item a day with the report.

### Second and third step

A lane that folds a reported pair into one change; a stale change offered for withdrawal in the person's inbox.

### Grounding

`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.archive_ready.ex:1`,
`packages/lagrange_loop/lib/lagrange/loop/finish.ex:63`,
`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.related.ex:1`.
