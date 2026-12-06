## Context

Evidence and code lines are in proposal.md. The routed path already exists for `prepush`, `precommit` and steps
(`Remote.gate/1`); the lane gate already runs any mix command on a sent bundle (`deployment/FR-1677`). What is missing
is the mapping for the mutation kind and a heavy admission for that one mix gate.

## Forward review

### Related changes

- Builds on `route-heavy-runs-to-the-seat-that-finishes-first` (`testing/FR-1347`) and
  `build-and-test-only-on-the-check-host` (`deployment/FR-1677`). Does not duplicate the draft
  `carry-a-runs-switches-to-the-gate-host`: the mix gate's SPEC carries the mutation run's arguments itself.

### Options

Two-way door: with the mapping removed the run is local again.

- A: map the kind to a mix gate and admit that mix gate as heavy (chosen): reuses the bundle, the result return and the
  SPEC encoding `lagrange-mix` already has.
- B: a new lane-gate gate `mutate` with its own argument parsing: a second encoding of the same arguments.

### Load and time budget

A mutation run costs what it costs today; it moves from the lane's host to a check-host heavy seat under that seat's
cost admission. The mapping adds one function clause and one SPEC encoding per ticket.

### Complexity

O(arguments) per routed ticket.

### Resource bounds

One heavy seat per mutation run, admitted like a `step:NAME` run; the bundle is bounded as a routed precommit's.

### Recursion and re-entry

The run on the seat must not enqueue a routed ticket again: it runs with `GATEHOUSE_LOCAL_ONLY=1`, which no seat run
of a mix gate is yet shown to set; task 2.1 checks it.

### Failure and degraded mode

No remote seat, or every remote seat refused: the ticket runs locally as today. A lost seat follows the routed
ticket's `lost` count (`queue.ex`) and falls back after two.

### Security and tenancy

The SPEC is the caller's own argument list; the lane gate's grant rules for mix gates are unchanged.

### Public interface

`Remote.gate/1` gains one kind; `lagrange-lane-gate`'s refusal text for a non-base64 `mix:` names the form.

### Observability

The ticket's route and seat show in `mix gatehouse.heavy status` as for any routed kind.

### Second and third step

Route `mix test` and `mix gatehouse.flake` the same way once a lane asks for them.
