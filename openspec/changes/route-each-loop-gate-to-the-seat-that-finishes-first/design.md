## Context

`Lagrange.Loop.Gate.check/4` runs in the loop's VM, and that VM runs many
turns at once. `Gatehouse.HeavyRun.Remote.run/2` and `start/4` pack the tree
inside `File.cd!/2`, which changes the working directory of the whole VM. The
loop must not call them in its own process.

## Decisions

### D1 The remote run is a subprocess

The check runs `mix gatehouse.remote precommit --seat NAME` with `cd:` set
to the worktree, the same way it runs `mix gatehouse.run`. The subprocess
bundles the tree, streams the host's output and exits with the host's
status. It prints `gatehouse.remote: NAME ...` and exits 1 when the seat
refuses. The check knows a run started on the host from the line
`lane-gate: seat ... runs tree TREE`. Without that line the run counts as
refused. A product whose pinned `gatehouse` has no `gatehouse.remote` task
prints no such line either, so the check falls back to a local run.
Option `:remote_command` replaces the argv head for tests.

### D2 The decision runs in the loop's VM

`Lagrange.Loop.Gate.Route.choose(dir, kind, opts)` gathers the inputs:

- `Remote.seats(dir)` and `Remote.report/1` for each seat. Each report is
  cached 30 s per process and given up after 20 s.
- The local report, `Seat.report(dir)` with the duration for `mix precommit`
  added: `Seat.duration("mix precommit", dir)`, else
  `Seat.duration("precommit", dir)`, which reads the passed `gate_run`
  events.

It calls `Route.decide/4` with no runs ahead. It then applies the
over-ceiling fallback: when the decision is `:local`, no seat had a finish
time, the local load is at or over the ceiling, and some remote seat
answered under its own ceiling, it takes the one with the most free cores.
It returns `{:local | {:remote, seat}, line}`. Option `:route` replaces it
for tests.

### D3 Reading the output

A started remote run's output goes to `parse/2` unchanged.
`lagrange-lane-gate` prints its own lines before and after the gate's
output, and `parse/2` ignores lines it does not know. The log is the route
line, then the remote output. On a fallback it is the route line, the remote
output, then a line `route: NAME REASON; running here` and the local output.

### D4 The verdict and the history

A green started run whose host tree equals `Worktree.snapshot_tree(dir)`
records `%{tree:, gate: "precommit", status: "ok", seat: NAME}` through
`Gatehouse.Verdicts.record/2`. This is the shape `Remote.settle/3` writes.

A local precommit appends `Seat.record("mix precommit", seconds, exit, nil)`
under the queue lock `Tickets.locked(Queue.dir(), ...)`, which is how the
heavy queue records its runs. A remote run's seconds are not written to the
local history, because they would skew the local seat's duration.

### D5 What stays local

A check routes only when all of these hold:

- the gate is `precommit`;
- there is no `:host`, so no `verify_host`;
- `:route` is not `false`.

`GATEHOUSE_LOCAL_ONLY=1` already makes `Remote.seats/1` return none. With no
seats the decision is `:local` and no ssh runs.

## Risks

- A remote precommit resolves its base from the repository's setting
  (`Gatehouse.Base.resolve/1`) and ignores the loop's `--base`. For a loop
  whose base is the repository's main branch the two are the same. A loop on
  another base gets a diff scope against main.
- The reports add up to 20 s per unreachable seat to a check. That is small
  next to a precommit of 5556 s.
