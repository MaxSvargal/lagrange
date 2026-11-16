# SCR-001: testing/FR-1296 follows an evaluated data file as code

Status: accepted

Recommended: accept; a followed evaluated file that defines no module and makes no call is data, a leaf, as in the module closure.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: target unreachable as written
Criterion: `testing/FR-1296` (its literal rule and `testing/FR-1296/S10`), against task 1.2's target that `mix gatehouse.reach --compare` prints no pair
Iterations affected: 1 (task 1.2, 2026-11-16)
Cost to date on this criterion: $0.00

## Current text

> a literal that names a file, or a glob without `**`, SHALL reach each
> matched file as a leaf with no out-edges, unless the naming code
> evaluates or compiles files, in which case it SHALL reach the matched
> files' top-level code and all of their modules.

and design.md Decision 3, second bullet.

## Why the loop cannot satisfy it

The test helpers reach `LagrangeTestKit.Tiers.root` and
`Gatehouse.Config`, which evaluate `.gatehouse.exs`. Under the text above
that file is followed as code. It defines no module and makes no call, but
it names 44 modules and 59 path literals, so its top-level code reaches all
of those modules and files. On this tree `mix gatehouse.reach --compare`
printed about 1.78 million test-and-file pairs that the module closure does
not hold; task 1.2's target is none. The module closure never followed the
file: it is a leaf there.

## Fault layer

Spec

The rule treats every file that evaluating code names as code, while a
file that only builds a value cannot run anything it names.

## Proposed replacement

> a literal that names a file, or a glob without `**`, SHALL reach each
> matched file as a leaf with no out-edges, unless the naming code
> evaluates or compiles files and the matched file defines a module or
> makes a call (a remote call, an `import` or a `use`, or a local call other
> than the forms that build a value), in which case it SHALL reach the
> matched files' top-level code and all of their modules.

Design.md Decision 3 states the same in its second bullet. No scenario
changes: `testing/FR-1296/S10`'s `x.exs` defines a module and stays code.

## Behavior change?

**YES**

A test whose code evaluates a data file (a settings file such as
`.gatehouse.exs`) keeps the file's bytes in its key and no longer reaches
the modules and files the data names, as in the module closure. A module
the data names and the code then calls stays reached through the code's
own edges and the configuration wiring.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (`testing/FR-1296`, the literal rule; a person edit, the spec is approved)
- [x] design.md (Decision 3)
- [ ] contract.yaml (no change: no scenario is added or removed)
- [x] tests (`packages/gatehouse/test/gatehouse/tests/reach_test.exs`, "an evaluated file that defines no module and makes no call is data")

## Alternatives considered

- (b) Cut the edge from `Gatehouse.Config` and `LagrangeTestKit.Tiers` by
  name: rejected, a name list in the reach code, and every other settings
  file evaluated the same way would widen closures again.
- (c) Keep the rule and drop the `--compare` target: rejected, the node
  closure would be wider than the module closure for almost every test,
  the opposite of the change's purpose.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: option (a); the module closure already treats the file as a leaf, so the node closure keeps parity with it.
