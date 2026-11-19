# SCR-001: a test module name resolves to nothing

Status: accepted

## Trigger

Signature: spec-refs-test-module
Criterion: specs/testing/spec.md, scenario testing/FR-1294/S1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - **GIVEN** `Gatehouse.GatesBesideTest` S1 and busy-loop processes at three times the core count

## Why the loop cannot satisfy it

`Gatehouse.OpenSpec.SpecRefs` resolves a module from the source
directories and the project's beams, and a test module is in neither.
Once the change is archived the scenario lands in
`openspec/specs/testing/spec.md`, and a trial archive gave a finding at
line 2035. A `refs:` baseline row would widen the check, so the archive
waits.

## Fault layer

Spec

## Proposed replacement

> - **GIVEN** `packages/gatehouse/test/gatehouse/gates_beside_test.exs` S1 and busy-loop processes at three times the core count

The test file is tracked, so the ref resolves and still names the same
test.

## Behavior change?

**NO**

Wording only: the same test, and it does not change.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] design.md
- [ ] tasks.md
- [ ] contract.yaml
- [x] specs (testing/FR-1294/S1 as above)

## Alternatives considered

- A row in `ops/baselines/spec_refs.baseline`: rejected by the owner on
  2026-11-19, a baseline row widens the check.

## Decision

By: person (~/.claude/standing-permissions.md items 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed. The owner chose an SCR over baseline rows.
Wording only, applied to specs/testing/spec.md.
