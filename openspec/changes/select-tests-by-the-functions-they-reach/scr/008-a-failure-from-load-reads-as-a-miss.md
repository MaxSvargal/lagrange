# SCR-008: a test file that fails from load reads as a miss

Status: accepted

Recommended: accept; a test file the node selection did not select that failed under a fault runs again alone under the same fault, and counts as a miss only when it fails again.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1298` (the replay), against task 4.1, which must report no miss before task 5.2
Iterations affected: 1 (lane `select-by-reach`, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-1298`:

> `mix gatehouse.reach.replay --count N --seed S` SHALL pick `N` function
> nodes at random from the nodes the tests reach, and for each one inject a
> fault that raises at the start of every clause, run the test files the
> module-level closure selects for that file, and report every test file
> that failed and that the node selection did not select, naming the
> function and the test file. It SHALL exit non-zero when it reports one,
> and SHALL restore every file it changed whatever the outcome.

## Why the loop cannot satisfy it

Task 4.1's replay (MEASURED 2026-11-17, design.md Decision 9) ran 18
faults over 6 h 46 min, each over up to 1675 test files, at load average
14 to 51. It reported 11 misses. 8 of them did not fail again: the same
mutated file over the same test files of the same app, at load 17 to 39,
passed all 8, and no edge reaches the mutated file from any of them. The
files that failed in those second runs failed on time and load (a closed
database pool, `assert wall < 1000` at 2233 ms, a 60 s test timeout), none
on the injected fault.

The replay leaves out only the test files that fail in its one run
without a fault. A fault whose run set is the whole tree runs about 50
minutes, so a timing failure in some unselected file is likely in each
such run, and every one reads as a miss. A replay of 20 faults on a busy
host does not report no miss even when the selection is sound, so task
4.1 cannot finish as written.

## Fault layer

Spec

`testing/FR-1298` defines a miss as any failed, unselected test file; a
second run before it counts changes what the replay reports.

## Proposed replacement

specs/testing/spec.md, `testing/FR-1298`, the sentence on what is
reported:

> ... run the test files the module-level closure selects for that file,
> run again alone, under the same fault, each test file that failed and
> that the node selection did not select, and report every one that fails
> again, naming the function and the test file. A test file that passes
> its second run SHALL be named as not repeated and SHALL NOT count as a
> miss.

A new scenario after S4:

> #### Scenario: a failure that does not repeat {#testing/FR-1298/S5}
> - **GIVEN** a fixture whose unselected test file fails under a fault on its first run and passes on its second
> - **WHEN** the replay runs
> - **THEN** it names the function and the test file as not repeated, reports no miss and exits 0

contract.yaml: `testing/FR-1298/S5`, `test/gatehouse/tests/reach_replay_test.exs`, app `gatehouse`.

## Behavior change?

**YES**

The replay runs each unselected failed test file a second time and
reports a miss only when it fails again; a failure that does not repeat
is printed, not counted. `testing/FR-1298/S2` (a miss that repeats) is
unchanged.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (one scenario line)
- [ ] specs/testing/spec.md (the sentence and the scenario above)
- [ ] tasks.md (a task: write S5 first in `reach_replay_test.exs` with the `:mix_test` stand-in, then the second run in `Gatehouse.Tests.ReachReplay`; Oracle: a replay with no second run fails S5, one that runs the second time without the fault fails S2)
- [ ] tests for `testing/FR-1298/S5`
- [ ] task 4.1's replay runs again after it

## Alternatives considered

- Run the replay only on a quiet host: rejected, a quiet host is not
  promised (dev1 and the developer Mac both run gates beside it), and the
  baseline itself takes 50 minutes there.
- Run the baseline twice and leave out every file that fails in either:
  rejected, a timing failure is not tied to a file, so a second baseline
  does not name the files that fail under the next fault's load.
- Count a miss only when the failure names the injected fault: rejected,
  a fault can break a test without its message reaching the output (a
  rescued error, a wrong value), and those are the misses that matter.
- A real miss whose failure depends on timing can pass its second run
  and be hidden; the full module-level run on `main` (Decision 8,
  SCR-006) is the net for it.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; a failure that does not repeat under the same fault is load, not a gap in the reach, and the full run on main stays the net.
