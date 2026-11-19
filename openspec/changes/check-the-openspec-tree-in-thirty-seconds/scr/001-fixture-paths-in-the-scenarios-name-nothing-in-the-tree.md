# SCR-001: fixture paths in the scenarios name nothing in the tree

Status: accepted

## Trigger

Signature: spec-refs-fixture-path
Criterion: specs/gates/spec.md, scenarios gates/FR-029/S1, S2 and S3
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - **GIVEN** a tree tracking `packages/demo/lib/demo/thing.ex` and specs naming `packages/*/lib/**/*.ex` and `packages/demo/{lib,test}/`
>
> - **GIVEN** a tree whose tracked top directory `packages/` holds an untracked file `packages/demo/tmp/run.log` and a spec naming `packages/*/tmp/*.log`
> - **THEN** it reports `packages/*/tmp/*.log` as naming nothing in the tree
>
> - **GIVEN** a tree tracking only `packages/demo/.formatter.exs` under `packages/demo/` and a spec naming `packages/demo/*.exs`

## Why the loop cannot satisfy it

The paths are files of the scenario's fixture tree, not of the repository.
Once the change is archived they land in `openspec/specs/gates/spec.md`,
and `Gatehouse.OpenSpec.SpecRefs` reads them as repository refs: a trial
archive gave 8 findings at lines 869 to 879 ("names nothing in the tree").
Adding them to the `refs:` baseline would widen what the check lets
through, so the archive waits.

## Fault layer

Spec

## Proposed replacement

> - **GIVEN** a fixture tree `<fx>` tracking `<fx>/packages/demo/lib/demo/thing.ex` and specs naming `<fx>/packages/*/lib/**/*.ex` and `<fx>/packages/demo/{lib,test}/`
>
> - **GIVEN** a fixture tree `<fx>` whose tracked top directory `<fx>/packages/` holds an untracked file `<fx>/packages/demo/tmp/run.log` and a spec naming `<fx>/packages/*/tmp/*.log`
> - **THEN** it reports `<fx>/packages/*/tmp/*.log` as naming nothing in the tree
>
> - **GIVEN** a fixture tree `<fx>` tracking only `<fx>/packages/demo/.formatter.exs` under `<fx>/packages/demo/` and a spec naming `<fx>/packages/demo/*.exs`

`<fx>` is the root of the fixture tree; a ref holding `<` is no path ref.

## Behavior change?

**NO**

Wording only: the scenarios test the same trees, and their tests do not
change.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [ ] design.md
- [ ] tasks.md
- [ ] contract.yaml
- [x] specs (gates/FR-029/S1, S2, S3 as above)

## Alternatives considered

- Rows in `ops/baselines/spec_refs.baseline`: rejected by the owner on
  2026-11-19, a baseline row widens the check.
- Drop the backticks: rejected, it hides the paths from the check rather
  than saying they are fixtures.

## Decision

By: person (~/.claude/standing-permissions.md items 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed. The owner chose an SCR over baseline rows.
Wording only, applied to specs/gates/spec.md.
