# SCR-005: every `use` drives its module, and `use Boundary` makes 217 modules whole

Status: accepted

Recommended: accept; a `use` of a module that the settings name in `tests: [inert_uses: [...]]` does not drive the module, and this repository names `Boundary`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1296` (all of a driven module), against task 5.1's target, a node selection under 200 tests for `aaee19ef` to `baf90dae`
Iterations affected: 1 (lane `select-by-reach`, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

specs/testing/spec.md, `testing/FR-1296`:

> All of a module SHALL be its body, its docs and its public functions, and
> every node of the module when its body has a `use`, a `@before_compile`
> or a call to `Module`.

## Why the loop cannot satisfy it

On `baf90dae` (MEASURED 2026-11-17, developer Mac) the node selection
for `aaee19ef` to `baf90dae` is 296 of 1612 test files, and the own
reach p50 is 311 files. Task 5.1 asks for under 200 and under 150; the
prototype met 156 and 96.

The width comes from one rule. 217 modules in `packages/*/lib` and
`ops/lib` open with `use Boundary`, so each is driven: calling any of its
functions reaches its body, and its body reaches every node of the
module, its private functions and attributes included. 213 test files
reach all of `Gatehouse.OpenSpec.Ids` this way: for example
`lagrange_loop`'s `spend_test.exs` calls `Lagrange.Loop.Case.tick`, which
calls `Lagrange.Loop.Watch.tick`, which calls `Gatehouse.OpenSpec.settings`;
`Gatehouse.OpenSpec` has `use Boundary`, so its body reaches `checks/0`,
which names every check module as a value.

`use Boundary` rewrites no function. Its `__using__` (boundary 0.12.0)
registers one attribute and adds `@before_compile Boundary.Definition`,
whose code reads `Module.defines?/3` and that attribute and calls nothing
of the module. A driven module is rewritten at compile time; this one is
only annotated.

With `use Boundary` not driving its module (an experiment, not
committed), the same diff selects 175 of 1612 and the own reach p50 is
251 (MEASURED 2026-11-17). Also not driving for `use Mix.Task`,
`use GenServer` and `use Gettext` changes neither number.

## Fault layer

Spec

The rule is sound for a `use` the parser cannot see into, and it is the
right default. It has no way to say that a known `use` rewrites nothing,
so a whole graph pays for the most common annotation in it.

## Proposed replacement

specs/testing/spec.md, `testing/FR-1296`:

> All of a module SHALL be its body, its docs and its public functions, and
> every node of the module when its body has a `use` of a module the
> settings do not name in `tests: [inert_uses: [...]]`, a
> `@before_compile` or a call to `Module`. A `use` of a named module
> SHALL still reach that module's body and its `__using__`.

A new scenario after S13 (or S12 if SCR-004 is declined):

> #### Scenario: a `use` the settings name as inert {#testing/FR-1296/S14}
> - **GIVEN** a module `A` with `use D`, `D` named in `tests: [inert_uses: ["D"]]`, a private function `p` no public function calls, and `p` calling `B.h`, and a test that calls `A.f`
> - **WHEN** the test's closure is computed
> - **THEN** it holds `D`'s file and not `B`'s file

`.gatehouse.exs`: `inert_uses: ["Boundary"]` under `tests:`, with a
comment that names the check above.

contract.yaml: `testing/FR-1296/S14`, `test/gatehouse/tests/reach_test.exs`, app `gatehouse`.

## Behavior change?

**YES**

Under `GATEHOUSE_CLOSURE=node`, a test that calls a function of a module
with `use Boundary` no longer reaches that module's other functions and
attributes. The module mode and `testing/FR-1296/S6` (an unlisted `use`)
are unchanged.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml (one scenario line)
- [x] specs/testing/spec.md (the sentence and the scenario above)
- [x] tasks.md (a task: write S14 first in `reach_test.exs`, then read `inert_uses` in `Gatehouse.Tests.Reach`; Oracle: a reach that ignores the list fails S14, one that drops the `use` edge to `D` fails S14's first clause, and S6 still passes)
- [ ] tests for `testing/FR-1296/S14`
- [ ] task 4.1's replay runs with the list in place, so a miss it finds counts against it

## Alternatives considered

- Read the `__using__` of a dependency from `deps/` and drive the module
  only when the quoted code defines functions or adds hooks that read
  them: rejected for now, `Boundary`'s own `__using__` adds a
  `@before_compile`, so a syntactic rule still drives it, and a rule
  that follows the hook into `deps/` is a second parser for code outside
  the repository.
- Name `Boundary` in the code: rejected, the reach is shared by every
  product, and each one has its own annotations.
- Keep the rule and relax task 5.1's target: rejected, the target is
  the reason to switch, and the wide reach costs every prepush.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: `use Boundary` rewrites no function, so naming it inert in the settings narrows the selection from 296 to 175 test files while an unlisted `use` still drives its module.
