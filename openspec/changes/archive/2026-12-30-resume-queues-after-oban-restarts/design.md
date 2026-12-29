# Design

`init/1` monitors the Oban supervisor (`Oban.whereis/1`) when
`start_paused` applies. On its `:DOWN`, the drain checks every
`health_interval_ms`: once a new instance is registered it is monitored,
and while the drain neither holds nor drains, the drain waits until
`Oban.check_all_queues/1` reports every configured queue, resumes them with
`local_only: true` if any is paused, and checks again until none is. A hold
keeps its own resume, which reaches the new instance by name; a drain keeps
the queues paused.

## Evidence

- `journalctl -u axonn@a` on `axonn-prod`, 2026-12-07: the `Oban` child
  restarted at 05:06:07Z after PostgreSQL came back; no drain resume
  followed.
- `Oban.check_all_queues(Oban)` over rpc after 06:27Z: all 31 queues
  `paused: true`; `oban_jobs` had no `completed_at` after 2026-12-06
  23:49Z. `Oban.resume_all_queues(Oban, local_only: true)` restarted them.
- Four Axonn runs admitted at 06:18Z and 06:27Z were marked stranded.

## Forward review

### Related changes

None open on the drain.

### Options

Two-way door: the change reverts with a pin bump. Building the Oban child spec unpaused after the first resume
needs a mutable spec; restarting the drain with Oban (`rest_for_one`)
would hold again for a full job window with no sibling to wait for.

### Load and time budget

One `check_all_queues` call every `health_interval_ms` (1 s) for the few
seconds after an Oban restart.

### Complexity

One monitor and one retried check in `Lagrange.Platform.Drain`.

### Resource bounds

One timer at a time per restart.

### Recursion and re-entry

The check reschedules itself until every queue runs; a second restart
during it starts the same check again, and both end once the queues run.

### Failure and degraded mode

A check that exits or raises while Oban starts counts as not yet running
and is retried.

### Security and tenancy

None.

### Public interface

None; the options stay the same.

### Observability

`Oban.check_all_queues/1` and the queue telemetry show the resume.

### Second and third step

None planned.
