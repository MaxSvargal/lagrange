# SCR-007: a Mix task run by its name is reached by no edge

Status: accepted

Recommended: accept; a string literal equal to the name of a Mix task the graph defines reaches all of that task's module, as a module used as a value does.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1296` (the edges), against task 4.1's replay (`testing/FR-1298`), which must report no miss before task 5.2
Iterations affected: 1 (lane `select-by-reach`, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-1296`, the edges from a node's code:

> - a remote call or capture of `M.f` SHALL reach `M`'s function `f`, or all
>   of `M` when `M` defines no `f`, or all of the longest defined prefix of
>   an unknown `M`;
> - a module used as a value SHALL reach all of it;

No edge follows a string.

## Why the loop cannot satisfy it

Task 4.1's replay (MEASURED 2026-11-17, design.md Decision 9) put a fault
in `Lagrange.Product.Upgrade.gate`, a private function of
`packages/lagrange_kernel/lib/lagrange/product/upgrade.ex`.
`upgrade_removed_packages_test.exs` failed on it and the node selection
did not select it. The test runs

    Igniter.compose_task("lagrange_kernel.upgrade", ["0000000", "ffffffff"])

and the task module `Mix.Tasks.LagrangeKernel.Upgrade` calls the
`Upgrade.gate_*` functions, which call `gate`. The test reaches
`upgrade.ex` only through `Upgrade.replace_removed_packages/1`, so the
module closure selects it and the node closure does not. A second run of
the same fault over the same test files fails it again on the injected
fault at `Upgrade.gate/2`.

A Mix task is called by its name in `Mix.Task.run/2`, `Mix.Task.rerun/2`,
`Igniter.compose_task/3`, and the arguments of a `mix` child process. The
name is a string, so no rule of `testing/FR-1296` makes it an edge, and
no code change can select the test without a new rule.

## Fault layer

Spec

The edges are listed in `testing/FR-1296`; a new one is a requirement
change.

## Proposed replacement

specs/testing/spec.md, `testing/FR-1296`, a new edge after "a module used
as a value SHALL reach all of it;":

> - a string literal equal to the name of a Mix task that a module of the
>   graph defines (`Mix.Tasks.A.B` is named `a.b`) SHALL reach all of that
>   module;

A new scenario after S14:

> #### Scenario: a Mix task run by its name {#testing/FR-1296/S15}
> - **GIVEN** a module `Mix.Tasks.Fx.Up` whose `run/1` calls `B.h`, and a test that calls `Mix.Task.run("fx.up", [])`
> - **WHEN** the test's closure is computed
> - **THEN** it holds the task's file and `B`'s file

contract.yaml: `testing/FR-1296/S15`, `test/gatehouse/tests/reach_test.exs`, app `gatehouse`.

## Behavior change?

**YES**

Under `GATEHOUSE_CLOSURE=node`, a node whose code holds a string equal to
a task name the repository defines reaches that task's module, so more
tests are selected. The module mode is unchanged.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (one scenario line)
- [ ] specs/testing/spec.md (the edge and the scenario above)
- [ ] tasks.md (a task: write S15 first in `reach_test.exs`, then the edge in `Gatehouse.Tests.Reach`; Oracle: a reach with no string edge fails S15, one that maps the name without `Macro.underscore` of each part fails it for a two-word part such as `lagrange_kernel`)
- [ ] tests for `testing/FR-1296/S15`
- [ ] task 4.1's replay runs again after it

## Alternatives considered

- Reach the task only from the known callers (`Mix.Task.run/2`,
  `Mix.Task.rerun/2`, `Igniter.compose_task/3`): rejected, a task is also
  run through a `mix` child (`System.cmd("mix", ["fx.up"])`) and through
  helpers that take the name as an argument, so the call site does not
  hold the name.
- Tag such test files `closure: :tree`: rejected, it widens each to every
  source change and moves a rule of the reach into each test file, where
  a new test forgets it.
- Leave it to the full run on `main`: rejected, task 4.1 asks for no miss
  before the default changes, and this one is certain, not a flake.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as recommended; a Mix task is run by its name, so the string is the only edge that selects its tests.
