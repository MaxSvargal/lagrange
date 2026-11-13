## Why

On 2026-11-13 the loop inbox held about 40 unanswered asks addressed to the
orchestrator (the coordinator's count from the inbox that day). Four
changes were held after 12 to 13 runs, each repeating the same ask,
"overflow: choose continue, split or rewrite for task ..."
(`runner.ex:1663`). Most of the others were base-conflict asks, "the base
... moved and conflicts with branch ... in: PATHS" (`runner.ex:743`). Those
held changes, not CPU, are why only 3 loops ran on a host with 32 turns.

Each new run of a held change starts its task again: the runner's `held`
set lives only for one run (`runner.ex:330-358`), so a restart picks the
parked task again, spends a session and parks it again with the same ask.
`coding-loop/FR-313` groups same-shape asks in the inbox and withdraws the
repeats once one is answered (`inbox.ex:180-240`), but nothing stops the
repeat runs. Asks also reach no one until someone opens the inbox.

## What Changes

- **An ask is a stream row when it is raised** (`coding-loop/FR-362`). A
  parked run appends an `ask` row to the host verdict stream
  (`deployment/FR-359`, draft `act-on-every-red-verdict-at-once`), and an
  answered or withdrawn ask appends its close. The idle alarm of
  `coding-loop/FR-356` covers an ask open for 15 minutes.
- **A parked task is not started again** (`coding-loop/FR-363`). A later run
  of the same change finds the waiting run of that task, holds the change
  with "waits on RUN" and starts no session; a same-shape ask from another
  run is folded into the open item, which counts it.
- **Asks with a rule are answered by the platform** (`coding-loop/FR-364`).
  A base conflict whose every path has a merge driver or a regenerating
  writer is merged with them, gated and answered; a conflict only in
  `mix.lock` or a lock file main moved is answered by taking main's lock
  and refetching; every rule answer leaves an audit row. Other asks stay
  for the orchestrator.

## Non-Goals

- Answering overflow asks by judgement. Choosing continue, split or rewrite
  is the steward's or a person's call (draft
  `steward-the-loop-host-by-a-written-policy`).
- New merge drivers. They are in draft `land-a-batch-in-one-command`; this
  change uses whatever `.gitattributes` declares.
- Changing the ask text or the inbox grouping of `coding-loop/FR-313`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-362` (asks in the stream),
  `coding-loop/FR-363` (no repeat run of a parked task), `coding-loop/FR-364`
  (rule answers).

## Impact

- lagrange_loop: `Lagrange.Loop.Runner` (picking and parking),
  `Lagrange.Loop.Inbox` (fold count), a rule module for base conflicts, and
  the `answer` path it calls.
- lagrange_host: the `lagrange-verdict` writer of the verdict stream, used
  for `ask` rows.
- Depends on `act-on-every-red-verdict-at-once`.
