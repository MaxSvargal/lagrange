## Context

`arrived/3` runs on a code loop whose change has every task ticked. It
calls `ArchiveReady.reasons/3` and either archives the change or parks it
with key `archive_ready` (`coding-loop/FR-269/S2`). `finish_red/5` already
does the repair loop for a red finish gate: it builds a task with
`Finish.repair_task/4`, records `finish_repair` and `repair`, runs it with
`run_task/2`, treats an empty repair by `coding-loop/FR-1506`, and parks
when repairs are spent.

Reuse record: `finish_red/5`'s round structure, `Finish.repair_task/4`,
the `repairs` config, `TaskLedger.unnoted/3`. New: an owner per reason
and one branch in `arrived/3`.

## Decisions

### D1 Owners in ArchiveReady

`reasons(root, id, owners: true)` returns `{:agent | :person, reason}`.
The reasons from `TaskLedger.unnoted/3` are `:agent`; every other reason
(unticked tasks, validity, deltas, SCRs, path references, the verify
grader, the after-archive findings) is `:person`. Without the option the
function returns strings as today, so the mix task and its callers do not
change.

### D2 The repair in arrived

When every reason is `:agent`, the mode is `:code` and the change has
used fewer than `repairs` archive repairs, `arrived/3` builds
`Finish.repair_task(change, :archive_ready, reasons, n)`, records
`finish_repair` with kind `archive_ready` and a `repair` row, runs it, and
calls `arrived/3` again. The repair text names each task and the line it
lacks, and says the note must name a test that fails when the edit it
describes is made. An empty repair counts as `coding-loop/FR-1506` says.

### D3 The park

Any `:person` reason, or spent repairs, parks as today with key
`archive_ready`, naming every reason; after repairs, the ask says how many
ran.

## Enforcement

`coding-loop/FR-1989/S1` to `S3` in the loop's suite.

## Risks

- A coder may write a note without making the edit it describes. The
  note's shape check is all the archive reads; the reviewer reads the
  note as for any task.

## Open questions

None.
