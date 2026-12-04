## Why

The copies check (`platform/FR-264`, `Gatehouse.Copies` in
`packages/gatehouse/lib/gatehouse/copies.ex`) refuses every exemption row
the base does not hold (`platform/FR-264/S5`,
`packages/gatehouse/lib/gatehouse/copies.ex:342`). Its design (D4 of
`extend-the-platform-never-copy-it`) says the person adds the first rows
when a product takes the pin. But the pin raise is itself a branch: the
rows it adds are rows the base does not hold, so the check refuses them,
and the product's precommit stays red with every copy the check finds.
Axonn and Reelsberry cannot raise their pin to Lagrange dad52d639b at all
(`## Evidence`).
The same trap waits for any later check that holds a baseline the base
must already have.

## What Changes

- **The pin raise takes a new check's baseline (`platform/FR-347`).**
  When `mix lagrange.upgrade` moves the pin past the commit that adds a
  check holding a baseline, it records that check's current findings in
  the product as baseline rows, each with an owner, an end date and a
  follow-up, before its precommit runs. It prints each row and names the
  files in the upgrade's commit message.
- **The check accepts the rows the pin raise adds, and only those
  (`platform/FR-348`).** A baseline row the base does not hold passes when
  the tree raises the Lagrange pin, the row names that pin, and the check
  did not exist at the base's pin. Any other new row still fails, as
  `platform/FR-264/S5` says, so a later branch cannot add one.
- Both rules hold for any check that declares a baseline, not only the
  copies check.

## Non-Goals

- Changing what the copies check finds, or the fields a row carries.
- Letting a branch that does not raise the pin add a row.
- Writing the follow-up changes that remove the rows. The upgrade names
  one per check; the product's orchestrator opens it.
- Raising a check's baseline after its first pin raise: a later raise
  meets a check its base already has, so nothing changes for it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-347` and `platform/FR-348`.

## Consumers

- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`, as Axonn
  and Reelsberry run it for their pin raise to dad52d639b, then the
  copies step of `mix gatehouse.tier`
  (`packages/gatehouse/lib/mix/tasks/gatehouse.tier.ex:63`); today it is
  red with 84 and 20 findings.
- RESHER: its known copies (design of `extend-the-platform-never-copy-it`,
  "Known copies") become rows the same way at its next pin raise.

Cost: one optional callback on `Gatehouse.Check`, one upgrade step, one
shared acceptance rule the copies check calls.
Escape hatch: a person may still write or delete rows by hand on main,
and a check that declares no baseline is not touched.

## Impact

- `packages/gatehouse/lib/gatehouse/check.ex`: an optional `baseline/1`
  callback.
- `packages/gatehouse/lib/gatehouse/copies.ex`: implements it; its
  base-held rule takes the pin-raise exception.
- `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`: a `baselines`
  step before `precommit` in `finish/4`, and the planned step in
  `--dry-run`.

## Metric

`pin_raises_blocked_by_a_new_check`: product pin raises that cannot land
because a check new since the old pin refuses its own first rows. Today 2
(Axonn and Reelsberry to dad52d639b); target 0.

## Evidence

Dated 2026-12-04, read on Lagrange dad52d639b.

| What | Where |
|---|---|
| A row the base does not hold fails | `packages/gatehouse/lib/gatehouse/copies.ex:340` to `:345`; `platform/FR-264/S5` |
| The base is the fork point's `copies.exemptions` | `packages/gatehouse/lib/gatehouse/copies.ex:404` to `:419` |
| The design leaves the first rows to the pin raise | `openspec/changes/extend-the-platform-never-copy-it/design.md:19` (D4) |
| The upgrade runs precommit last and commits nothing | `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:410` to `:432` |
| Axonn's pin raise to dad52d639b | the copies check reports 84 findings |
| Reelsberry's pin raise to dad52d639b | the copies check reports 20 findings |
