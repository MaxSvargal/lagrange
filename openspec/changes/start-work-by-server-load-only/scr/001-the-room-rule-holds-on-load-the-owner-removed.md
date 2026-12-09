# SCR-001: The room rule holds a turn on load and check seats, which the owner removed

Status: accepted

Recommended: narrow `coding-loop/FR-1922` to the swap-only room and `coding-loop/FR-523` to a steal reading that bounds no turn, as the base already ships.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1922`, `coding-loop/FR-523`
Iterations affected: task 1.1 (lane host-1209, base 2582c7c4ee)
Cost to date on this criterion: not measured

## Current text

> Before it takes a turn slot, every loop turn (coder, reviewer and planner)
> SHALL ask whether the servers have room, and SHALL start only while both
> hold: the check seats the checkout names (`testing/FR-1347`) are together
> under 90% busy [...]; and this machine is not overloaded, its one-minute
> load net of steal (`coding-loop/FR-523`) under its cores and no page
> swapped out over one second.

> The load that `coding-loop/FR-1922` compares with the machine's cores SHALL
> be the one-minute load times the share of CPU time not in the steal column
> of `/proc/stat` since the previous reading.

## Why the loop cannot satisfy it

Base commit ea5199f7ef built this change's room as written. Base commit
e52f093339 ("Hold a coding turn on swap growth alone, never on check load")
then cut it to swap growth alone, on the owner's rule of 2026-12-04 that
checks never block coding: on 217 the checks make the load, so a hold on the
load or on the check seats makes coders wait on checks. Building task 1.1 as
written would revert e52f093339. The same contradiction dropped
`coding-loop/FR-618` (`admit-coders-and-agents-by-measured-load/scr/001`).

## Fault layer

Spec

The requirement text predates a later owner decision the base already carries.

## Proposed replacement

a) `coding-loop/FR-1922`: "Before it takes a turn slot, every loop turn
   (coder, reviewer and planner) SHALL ask `Lagrange.Loop.Room` whether this
   machine has room, and SHALL start only while no page was swapped out over
   one second. Neither the load nor the check seats SHALL hold a start: no
   `load_per_core` bound, no halving while a proof runs or a heavy run is
   aged, no seat asked. While a turn waits, status SHALL show the hold
   `load:<turns dir>` with the swap growth, and the hold SHALL lift once the
   swap stops growing. Running turns SHALL NOT be stopped."
   - S1: GIVEN 4 cores at load 5.0, or 12 pages swapped out in the second
     read; THEN the first starts, the second waits with
     `waiting: 12 pages swapped out in 1 s` and starts once the swap stops
     growing (`load_admission_test.exs`).
   - S2: GIVEN a machine at load 0.5 reading 2 pages swapped out; THEN the
     room answers `waiting: 2 pages swapped out in 1 s`, reading no load and
     asking no check seat (`load_admission_test.exs`).
   `coding-loop/FR-523`: the load read net of steal stays in
   `HostProfile.reading/0` and holds no turn; S1 becomes "16 cores, load 30,
   steal 0.4 and one running turn: a turn starts and status shows no load
   wait" (`load_admission_steal_test.exs`); S2 is unchanged.
   `coding-loop/FR-1923` stays as written.
b) Reinstate the load and seat holds e52f093339 removed and build task 1.1
   as written.

## Behavior change?

**YES**

Against the change's text, no turn holds on load or on check seats; against
the base, nothing changes: the base already runs (a). Decided by the
orchestrator as the person under standing grants 1 and 13
(`~/.claude/standing-permissions.md`), taking the recommended answer.

## Blast radius

coupled
Capabilities affected: coding-loop, loop-resources

## Downstream regeneration required

- [x] contract.yaml: unchanged; its rows already point FR-1922 S1 and S2 at `load_admission_test.exs` and FR-523 S1 at the steal test
- [x] specs/coding-loop/spec.md (FR-1922 and FR-523 text and scenarios)
- [x] tasks.md (task 1.1 to the swap-only room, covered by the base)
- [x] tests for `coding-loop/FR-1922/S1`, `S2`, `coding-loop/FR-523/S1` (already on the base)

## Alternatives considered

(b) reinstates holds on load the owner removed on 2026-12-04, so coders
would wait on checks again; rejected. Dropping the change is also rejected:
`coding-loop/FR-1923` (accounts never cap turns) and the removal of
`coding-loop/FR-412` and `FR-413` still need archiving into the living specs.

## Decision

By: orchestrator as the person (standing grants 1 and 13)
Date: 2026-12-09
Option: (a)
Rationale: the base already holds a turn on swap growth alone (e52f093339), on the owner's 2026-12-04 rule that checks never block coding; FR-1922 as written would undo it. Logged in decisions.tsv.
