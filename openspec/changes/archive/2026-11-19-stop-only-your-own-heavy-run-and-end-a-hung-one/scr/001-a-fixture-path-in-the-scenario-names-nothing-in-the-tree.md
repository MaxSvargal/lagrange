# SCR-001: a fixture path in the scenario names nothing in the tree

Status: accepted

## Trigger

Signature: spec-refs-fixture-path
Criterion: specs/testing/spec.md, scenario testing/FR-1357/S1
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - **GIVEN** the fixture of `testing/FR-1298/S1` with an uncommitted change to `lib/fx/a.ex`
> - **THEN** it exits non-zero naming `lib/fx/a.ex`, runs no test, and the file holds the uncommitted change

## Why the loop cannot satisfy it

`lib/fx/a.ex` is a file of the fixture, not of the repository. Once the
change is archived it lands in `openspec/specs/testing/spec.md`, and
`Gatehouse.OpenSpec.SpecRefs` reads it as a repository ref: a trial archive
gave 2 findings at lines 2017 and 2019. A `refs:` baseline row would widen
the check, so the archive waits.

## Fault layer

Spec

## Proposed replacement

> - **GIVEN** the fixture of `testing/FR-1298/S1` with an uncommitted change to `<fx>/lib/fx/a.ex`
> - **THEN** it exits non-zero naming `<fx>/lib/fx/a.ex`, runs no test, and the file holds the uncommitted change

`<fx>` is the root of the fixture; a ref holding `<` is no path ref.

## Behavior change?

**NO**

Wording only: the scenario tests the same fixture, and its test does not
change.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] design.md
- [ ] tasks.md
- [ ] contract.yaml
- [x] specs (testing/FR-1357/S1 as above)

## Alternatives considered

- A row in `ops/baselines/spec_refs.baseline`: rejected by the owner on
  2026-11-19, a baseline row widens the check.

## Decision

By: person (~/.claude/standing-permissions.md items 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed. The owner chose an SCR over baseline rows.
Wording only, applied to specs/testing/spec.md.
