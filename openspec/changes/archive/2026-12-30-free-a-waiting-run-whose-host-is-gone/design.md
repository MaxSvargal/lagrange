## Context

A waiting run's loop records the worktree it parked in. `coding-loop/FR-587`
returns a parked loop's slot and keeps the run's changes under its kept ref
`refs/loop/<run8>/<task>`, so the slot itself holds nothing the answer needs.
`coding-loop/FR-375` re-adds a missing worktree at the recorded path, which
fails when that path lay under another host's home.

## Evidence

- Host 178, 2026-12-07T23:00Z: `mix lagrange.loop answer <run> TEXT` prints
  `not delivered after 3 tries: could not make directory
  /home/dev1/loops/_loop/slots/resher-95382337: permission denied`.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:5943`: a recorded path
  that is no slot and no directory goes to `Worktree.checkout/4`, whose
  `File.mkdir_p!` (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:68`)
  raises.
- `packages/lagrange_loop/lib/lagrange/loop/stop.ex:149`: a loop with an
  outcome is refused, `waiting` included.
- Reproduced in `packages/lagrange_loop/test/free_a_waiting_run_whose_host_is_gone_test.exs`
  with the recorded path `/nonexistent-retired-host/...`: the same
  `could not make directory ... permission denied` on the base.

## Goals / Non-Goals

Goal: every change held by a loop that ended `waiting` on a gone host can be
freed by one command, without losing work the repository still holds.
Non-goals: see the proposal.

## Decisions

- **D1. Re-home by slot root, not by host name.** A recorded worktree that is
  not a directory here and whose parent is not this host's pool directory is
  another host's; the answer takes a slot of this pool through the existing
  `take_slot` (`coding-loop/FR-587`), which restores from the branch, else the
  kept ref's parent, and the kept diff on top.
- **D2. Fail closed on missing work.** When the kept ref (or the branch, for a
  run that kept no ref) is not in this repository, the run ends `abandoned`
  instead of starting from the base: the answer was given to work that is gone.
- **D3. One end path.** `Inbox.abandon_run/3` ends a waiting run `abandoned`
  and closes its ask, for both the answer and `stop --release`; the caller
  settles or finishes the loop, so its keys go back by `coding-loop/FR-293`.
- **D4. `abandoned` is a new end state** of a task run and of a loop, not
  `failed`: a person reads that the run was given up, not that the harness
  broke.
- **D5. `stop --release` only.** Without `--release` an ended loop is still
  refused (`coding-loop/FR-395/S4`); freeing a parked run is the release.

## Risks / Trade-offs

- [A host with no pool and a gone recorded path still fails as before] -> out
  of scope; such a host keeps `coding-loop/FR-375`.
- [A plain worktree removed on a host that has a pool is now re-homed into a
  slot] -> the run's work comes from its branch and kept ref either way.

## Forward review

### Related changes

- Builds on `answer-in-a-slot-no-other-run-holds` and `free-the-slots-parked-loops-hold`
  (`coding-loop/FR-587`): the slot an answer takes and the kept ref it restores from.

### Options

Two-way door: a run on a host with a pool and a reachable worktree is answered as today;
`abandoned` only adds an end state.

### Load and time budget

One `git rev-parse` per answer whose worktree is gone, then the slot take of `coding-loop/FR-587`.

### Complexity

O(waiting runs of the loop) for `stop --release`; O(1) per answer.

### Resource bounds

No new process or store; one event per abandoned run.

### Recursion and re-entry

An abandoned run no longer waits, so a second delivery or stop finds nothing to act on.

### Failure and degraded mode

A pool that stays full keeps the run waiting with its answer (`coding-loop/FR-587/S3`); missing
work ends the run `abandoned` with its reason, never a run from the base.

### Security and tenancy

n/a: the answer only acts in this host's pool and this repository.

### Public interface

New task run state and loop outcome `abandoned`; `stop --release` accepts a loop that ended
`waiting`; `Lagrange.Loop.Inbox.abandon_run/3`.

### Observability

`worktree_restored` carries `rehomed_from`; `abandoned` events and the closed ask name the reason;
`log` and `status` print the `abandoned` outcome.

### Second and third step

The watch could abandon such runs on its own once a host is marked retired.
