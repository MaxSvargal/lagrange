## Context

A prepush is the heaviest run the machines hold. The owner's rule of
2026-12-04 allows it from a loop's train or main verdict and from the
orchestrator only. An agent session has `GATEHOUSE_ACTOR=agent`; a lane and
a loop turn also have `GATEHOUSE_LOOP=1`, so neither variable tells the
runner's own runs from an agent's.

## Decisions

### D1 - one grant variable, set by the runner's code

`GATEHOUSE_PREPUSH_BY` names who holds the grant: `loop-train`,
`loop-verdict` or `orchestrator`. Only runner code sets it
(`Lagrange.Loop.Gate.check/4` for its prepush), and the agent CLI unsets it
for every turn, so a turn never inherits it from the runner's environment.
The grant is a declaration, not a secret: it stops an agent that follows
its instructions, which is the case the rule is about. A person needs no
grant: an unset or non-`agent` actor is never refused, `orchestrator`
included (`ops/lib/land.ex` sets it).

### D2 - Gatehouse refuses at the gate's entry

`Gatehouse.PrepushGrant.refuse!/1` runs at the start of
`Gatehouse.Gates.main/3` for `:prepush` and in `Gatehouse.Tests.Lanes` for
the full-suite run, before any seat, mirror fetch or compile of the tests.
It exits 77, the shim's code, with one message naming the instead: the
tests of the touched files, `mix precommit` once, `prepush=skipped` in the
hand-back, and the train runs the one prepush. A `--set`, path or
`gatehouse.affected` run is not the full suite and is not refused, so
`precommit` and a lane's focused tests keep working.

### D3 - the lane gate needs the grant explicitly

ssh carries no environment, so `lagrange-lane-gate` cannot read the
caller's actor; a mix spec carries it, since `lagrange-mix` sends the
`GATEHOUSE_*` variables. A heavy request (`prepush`, `step:gatehouse.lanes`,
and a `mix:SPEC` from an agent whose first task is `prepush`,
`gatehouse.lanes` or `test.lanes` with no argument but `--full`) is refused with 77 unless it carries
`--grant=HOLDER` (holder: `loop-train`, `loop-verdict`, `orchestrator`,
`person`) or, for a mix spec, `e:GATEHOUSE_PREPUSH_BY=HOLDER`. The check
runs before the seat claim. `Gatehouse.HeavyRun.Remote` adds `--grant` from
`Gatehouse.PrepushGrant.holder/0` whenever the caller holds one (a person
is `person`), so `gatehouse.remote prepush`, the routed heavy queue and
`Land.Steps` keep working for their holders; `lagrange-trainq` passes
`--grant=orchestrator`.

### D4 - names

The holder values are fixed strings, not configuration: no product names
them differently, and a new holder is a spec change.

## Risks

- A caller of the lane gate not listed here loses its prepush until it
  passes `--grant`. Searched: `Gatehouse.HeavyRun.Remote`, `lagrange-trainq`
  and `lagrange-mix` are the only callers in the repository.
