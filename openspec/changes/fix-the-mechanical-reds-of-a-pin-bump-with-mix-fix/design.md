## Context

All three reds name their own repair, in words. Each check already holds the value to write.

## Decisions

- D1. Each repair is a Mix task the owning package ships through `:gatehouse_fixes`, so `mix fix` finds it with no
  change to `Gates.fix/2` and a product with neither package runs nothing.
- D2. The registry edit is a text insert into the `retired_flows:` option of the product's `use ...Registry` call, sorted
  and unique; a registry that does not use the option in a form the task can read is reported, not rewritten.
- D3. The ceiling file only falls: the task writes `min(count, ceiling)` and prints both.
- D4. An exemption row is deleted only when `exemption_findings/4` says its copy is gone; a live or expired row that still
  matches is never touched.
- D5. `lagrange.upgrade` calls `fix` as a step in its plan, between the playbook steps and `precommit`, so its report shows
  what changed.

## Reuse record

Reused: `StepRegister.check/3`, `Tier.verdict/3`, `Copies.exemption_findings/4`, `Gates.shipped_fixes/2`. Not used: a
new fix registry; the shipped-fix env is it.

## Enforcement

Tests key `verification/FR-9124/S1`, `FR-9129/S1` to `S3` and `FR-9130/S1`.

## Forward review

### Related changes

- `close-the-ratchet-and-surface-follow-ups`: ratchet follow-ups; untouched.
- `drop-the-upgrade-steps-both-products-have-run`: upgrade steps; untouched.

### Options

Two-way door: each fix task is dropped from its `gatehouse_fixes` env alone.

### Load and time budget

Three small file edits per `mix fix`; seconds.

### Complexity

O(R) for R registry names and exemption rows.

### Resource bounds

Files only; nothing grows.

### Recursion and re-entry

None: a second `mix fix` finds nothing to change.

### Failure and degraded mode

An unreadable registry or ceiling file is named and left as it is.

### Security and tenancy

Edits only the product's own files, never the platform's.

### Public interface

New: two shipped fix tasks and the upgrade's `fix` step.

### Observability

The upgrade report lists each file changed; `hand_fixed_pin_bump_reds`.

### Second and third step

Other one-answer reds can ship their own fix the same way.
