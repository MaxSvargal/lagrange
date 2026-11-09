## Why

A generated application's own `mix precommit` compiles with
`--warnings-as-errors` (`Gatehouse.Steps`, the `compile` step the
generated `.gatehouse.exs` lists). So a warning in code the generator
wrote fails the application's first gate, and the person or agent who
just generated it spends their first turn on a fault that is not
theirs.

Nothing in Lagrange compiles a generated application of the generator's
own combinations before it ships. `Ops.Starter.check/2` compiles the
`lagrange_kernel.install` starter with warnings as errors
(`platform/FR-076`), which holds none of `lagrange_gen`'s entities,
operations, accounts, organizations or subscriptions. The
`lagrange_gen` suite compiles single generated modules
(`views_test.exs` and `lists_test.exs` through `Code.compile_string/1`)
but never a whole application, where warnings come from: an unused
helper (`Forms.helpers/1` writes the private `value/3` and `shown/1`
into every update form, including one whose only inputs are toggles,
which read the record directly), an unused alias, a variable bound in
one scope's clause and not another's.

## What Changes

- **Every combination the generator offers compiles clean
  (`platform/FR-233`).** A check generates one application per fixture
  plan covering the generator's items and entity scopes, and compiles
  each with `--warnings-as-errors`; a warning from a file the generator
  wrote fails the check and names the file, the line and the plan.

## Non-Goals

- Running the generated applications' tests. That is the generated
  operation and view tests' job and the promoted suite's
  (`scaffold_generated_app_tests_on_the_kit`).
- Warnings from dependencies. The check counts only files the generator
  wrote.
- Renaming the record input from `id`. Generated forms and the probe
  agree on `id`; nothing here is fixed by another name.

## Metric

- Generator combinations compiled with warnings as errors before a
  change lands: 0 today; target every fixture plan.

## Risks and decided questions

- **Q1. Which combinations?** Decided: five fixture plans, each a
  plan the generator's items accept: visitor entities only; accounts
  with a visitor entity that follows the account and its create, update
  and delete; an account-only entity; organizations with an
  organization-scoped entity and a role; subscriptions. A new item adds
  its plan here in the same change.
- **Q2. Where does it run?** Decided: in the `packages_compile_alone`
  gate step after `Ops.Starter.check/2`, sharing its fetched deps. Task
  1.3 measures it; if the five builds add more than 60 seconds to that
  step, they move to the post-push canary, and the record says so.
- Risk: the first run finds warnings in the current generator. Task 1.2
  fixes each at its cause in the generator, not by a compiler option.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-233`.

## Impact

Apps touched: `lagrange_ops` (the `ops` project: the check, its gate
call and its test) and `lagrange_gen` (the fixture plans and the
generator fixes).

- `ops/lib/generated_apps.ex`: new, generates and compiles the fixture
  plans.
- `ops/lib/gates/runs.ex`: calls it after the starter.
- `packages/lagrange_gen/test/fixtures/plans/`: the five plans.
- Whatever generator modules the first run finds warnings in.

## Consumers

- Axonn: generated applications start warning-free. No call changes.
- Reelsberry, RESHER: none.
