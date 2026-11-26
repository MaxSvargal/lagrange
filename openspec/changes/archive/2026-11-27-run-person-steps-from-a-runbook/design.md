## Context

See proposal.md, Why. Person steps today are shell scripts the
orchestrator writes per case. Hooks already refuse protected paths and
person-gated commands by actor (`Gatehouse.Actor`, `GATEHOUSE_ACTOR`).
`Gatehouse.Seat` already writes a LaunchAgent plist and loads it with
`launchctl bootstrap`.

## Goals / Non-Goals

**Goals:** the same steps run the same way every time, stop at the first
failure, and leave a log a person can read; approved steps run one at a
time, once each, without a terminal tab.

**Non-Goals:** more power for any actor.

## Decisions

- **D1. A step list, not a script.** The runbook is a plain file of one
  step per line, `kind arguments`. The runner is Elixir, runs each step as
  one command without a shell string join, and checks its exit code.
  *Alternative:* a template for bash with `set -e`. Rejected: the `if`
  and pipes still hide a failure.
- **D2. Trailers in one paragraph.** The `commit` step builds the message
  itself so `Approved-By` lines sit in the last paragraph with `Change:`
  and `Co-Authored-By:`, which `git interpret-trailers` reads.
- **D3. Stop first.** The first non-zero step ends the run. `check` exists
  so a person's own gate command (for example `mix precommit`) can stop
  the `push` after it.
- **D4. Log shape.** One line per step: step number, kind, exit code,
  seconds, written beside the run's journal; the summary line goes to
  stdout last.
- **D5. The queue is directories.** The queue root is
  `LAGRANGE_PERSON_QUEUE`, else `~/.local/state/lagrange/person-queue`. It
  holds `pending/NAME`, `approved/SEQ-NAME` with `approved/SEQ-NAME.approved`,
  `done/SEQ-NAME/` (the runbook, `state`, `exit`, `output.log`, `started`,
  `ended`) and `refused/SEQ-NAME/` (the runbook and `reason`). SEQ is six
  digits, one more than the highest in `approved/`, `done/` and
  `refused/`. A runbook's first line may be `in DIR`: the steps run there.
  *Alternative:* a database or a single journal file. Rejected: a person
  reads and fixes a directory with `ls` and `mv`.
- **D6. Approval is a move plus a marker.** `queue approve NAME` refuses
  under actor `agent` or `runner`; otherwise it writes the marker
  (`sha256: HEX`, `by: ACTOR`, `at: ISO8601`) and renames the runbook into
  `approved/` in one directory. The runner checks the marker's digest
  against the file it is about to run. Limit: all of this runs as one
  account, so a process that ignores the actor convention can write a
  marker; the marker stops a runbook edited after approval and an agent
  that uses the command, not a hostile process. A signature would need a
  key the agents cannot read, which this account does not have.
- **D7. Once and one at a time.** `queue run` binds a loopback TCP port
  (`LAGRANGE_PERSON_QUEUE_PORT`, default 47615) as its lock, which the OS
  frees when the process dies; a second runner that cannot bind prints
  `person queue: another runner holds it` and exits 0. For each item in SEQ
  order it renames `approved/SEQ-NAME` to `done/SEQ-NAME/runbook`, writes
  `state: running`, runs the runbook through D1 to D4 with
  `GATEHOUSE_ACTOR` removed (a person), output to `output.log`, then writes
  `exit` and `state: ok|failed`. A crash leaves `state: running`; the next
  runner marks it `lost` and never runs it again. Items are independent: a
  chain that needs the step before it to pass is one runbook.
- **D8. The LaunchAgent.** `queue install [--print]` writes
  `~/Library/LaunchAgents/dev.lagrange.person-queue.plist` with
  `WatchPaths` on `approved/`, `StartInterval` 60 and `ProgramArguments`
  running `mix gatehouse.person queue run` in the checkout it was installed
  from, then loads it as `Gatehouse.Seat` does. `--print` only prints the
  plist.

## Forward review

### Related changes

- `run-a-person-gated-command-after-a-chat-answer` (depends: who may run a
  person-gated step).
- `run-gates-on-a-check-host-first` (compatible: a `check` step can call
  `lagrange-ci`).

### Options

Two-way door: a new command and a directory; removing the LaunchAgent
returns to terminal tabs.

### Load and time budget

One process per minute that lists four directories when idle; the steps'
own cost when an item runs.

### Complexity

O(items) per run; one item at a time.

### Resource bounds

`output.log` per item, no cap: the items are a handful a day. The lock is
one port.

### Recursion and re-entry

A runbook step that calls `queue run` finds the lock held and exits 0.

### Failure and degraded mode

A refused or lost item is left in `refused/` or `done/` with its reason;
the queue goes on with the next item. The runner down: approved items wait
in `approved/`, visible to `queue status`.

### Security and tenancy

The runner runs steps as a person, which is the point; the approval guard
is D6 with its limit. No secret is written to the queue.

### Public interface

`mix gatehouse.person RUNBOOK`, `mix gatehouse.person queue
add|approve|run|status|install`, `LAGRANGE_PERSON_QUEUE`,
`LAGRANGE_PERSON_QUEUE_PORT`.

### Observability

`queue status` lists every item with its state and exit; `done/*/output.log`.

### Second and third step

The loop's parked runs can add their answer's runbook to the queue; a
second account for the runner would make D6 a real boundary.

### Grounding

`packages/gatehouse/lib/gatehouse/seat.ex`, `packages/gatehouse/lib/gatehouse/actor.ex`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:966`.

## Reuse record

- `Gatehouse.Actor` for the approving actor: reused.
- `Gatehouse.Seat`'s plist writing and `launchctl bootstrap`: reused.
- Candidates not taken: `Gatehouse.HeavyRun.Queue` (tickets for gate runs
  with load windows, not one-shot person steps), a `flock` on a file
  (absent on macOS).

## Enforcement

The runner itself: it refuses an item without a matching marker, and the
approve command refuses an agent or runner actor.
