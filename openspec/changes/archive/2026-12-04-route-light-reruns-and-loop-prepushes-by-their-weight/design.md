## Context

`testing/FR-935` keeps a light run off the heavy queue on one machine.
`testing/FR-1349` and `testing/FR-1347` moved runs between machines and
did not carry the rule along: a precommit step's rerun is sent as a heavy
step, and the loop's prepush never asks the route at all. See the
proposal's Evidence for the runs of 2026-11-21.

## Goals / Non-Goals

Goals: a light rerun waits on no heavy run on any seat; the loop's prepush
runs on the seat that finishes first; a holder that only waits ends at the
hang bound. Non-goals: the proposal's Non-Goals.

## Decisions

### D1 The rerun names its weight in the gate

`Gatehouse.Gates.Overload` knows the gate it reruns for. For a light gate
it sends `"kind" => "precommit-step:" <> name`. `lagrange-lane-gate`
accepts `precommit-step:NAME` beside `step:NAME`, checks the name the same
way, and runs it on the precommit branch: the idle-core floor, the
precommit wall time, no `mix gatehouse.heavy`. A seat whose entry predates
the gate refuses it with exit 2, and the rerun falls back to the local
seat as any refused rerun does.

### D2 Wait notes go through one function

`Gatehouse.HeavyRun` prints its wait notes through one function that
prefixes nothing new but sends them to the group leader as a tagged
request. `Gatehouse.HeavyRun.Bound` passes the request on like any other
and does not set `output?` for it; it keeps the last note to name in its
hung line. Any other output still counts.

### D3 The loop prepush asks the route like the queue does

`Lagrange.Loop.Gate.route?/2` admits `prepush` when the caller's options
carry `route: true`, which `Lagrange.Loop.Staging` and the landing pass.
`routed/6` then calls `Route.decide/4` with the queue's local report, the
local queue's kinds ahead, and the remote reports, and on a remote win
runs the `remote_command` with `prepush`. The verdict of a remote run is
recorded on the tree as `coding-loop/FR-723` records a precommit's.

### D4 Each seat's lock names its gate's weight

`take_seat` writes the gate into the seat's lock beside `pid` and
`client`. Before it takes a seat for a heavy gate, the entry counts the
live seats whose gate is heavy; at `LANE_GATE_SEATS - 1` it refuses with
exit 75 and the holders' line, which the caller reads as a busy host and
routes elsewhere or retries. A light gate counts nothing new. With one
seat, heavy gates may take it, as before.

## Risks / Trade-offs

- A prepush on the check host competes with the person's lane prepushes
  there; the route counts its queue, so it goes there only when it would
  still finish first.
- A seat's entry older than D1 refuses `precommit-step:`; the converge of
  the loop_host role installs both sides together.
