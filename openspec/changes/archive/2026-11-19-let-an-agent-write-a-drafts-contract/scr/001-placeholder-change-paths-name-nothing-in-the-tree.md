# SCR-001: placeholder change paths name nothing in the tree

Status: accepted

## Trigger

Signature: spec-refs-fixture-path
Criterion: specs/verification/spec.md, scenarios verification/FR-1342/S4 and S5
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - **WHEN** an agent's Bash call writes `openspec/changes/x/contract.yaml` and another writes `openspec/changes/y/contract.yaml` by a redirection
>
> - **GIVEN** `readonly:` holding `openspec/changes/**/contract.yaml`, and an agent's diff that changes `openspec/changes/archive/x/contract.yaml` whose `.openspec.yaml` reads `status: draft`
> - **THEN** it blocks naming `openspec/changes/archive/x/contract.yaml`

## Why the loop cannot satisfy it

`x` and `y` are changes of the scenario's checkout, not of the repository.
Once the change is archived the scenarios land in
`openspec/specs/verification/spec.md`, and `Gatehouse.OpenSpec.SpecRefs`
reads the paths as repository refs: a trial archive gave 3 findings at
lines 1804 to 1810. A `refs:` baseline row would widen the check, so the
archive waits.

## Fault layer

Spec

## Proposed replacement

> - **WHEN** an agent's Bash call writes `openspec/changes/<x>/contract.yaml` and another writes `openspec/changes/<y>/contract.yaml` by a redirection
>
> - **GIVEN** `readonly:` holding `openspec/changes/**/contract.yaml`, and an agent's diff that changes `openspec/changes/archive/<x>/contract.yaml` whose `.openspec.yaml` reads `status: draft`
> - **THEN** it blocks naming `openspec/changes/archive/<x>/contract.yaml`

`<x>` and `<y>` stand for the changes `x` and `y`; a ref holding `<` is no
path ref.

## Behavior change?

**NO**

Wording only: the scenarios test the same checkouts, and their tests do
not change.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] design.md
- [ ] tasks.md
- [ ] contract.yaml
- [x] specs (verification/FR-1342/S4 and S5 as above)

## Alternatives considered

- Rows in `ops/baselines/spec_refs.baseline`: rejected by the owner on
  2026-11-19, a baseline row widens the check.

## Decision

By: person (~/.claude/standing-permissions.md items 1 and 13)
Date: 2026-11-19
Rationale: accepted as proposed. The owner chose an SCR over baseline rows.
Wording only, applied to specs/verification/spec.md.
