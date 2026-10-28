## Why

`Lagrange.Effects` is a transactional outbox:

- each run is "written in the transaction of the action that recorded it"
  (`effects/run.ex:4`);
- its job is "inserted in the caller's transaction" (`effects/outbox.ex:4`);
- a worker attempts each run, and operators retry or discard it
  (`effects.ex:2-5`, `platform/FR-021`).

"Effects" reads as an effect system or a UI effect. The pattern's
standard name is outbox, and the module that does the work is already
called `Lagrange.Effects.Outbox`. No spec text names the module.

Depends on: none.

## What Changes

- `Lagrange.Effects` becomes `Lagrange.Outbox`, with `Outbox.Run`,
  `Outbox.Attempt` and `Outbox.Workers.RunEffect`. The current
  `Effects.Outbox` functions move onto `Lagrange.Outbox`.
- `Lagrange.Effects` stays for one pin as a deprecated alias module that
  delegates, and `Lagrange.Effects.Workers.RunEffect` stays as an Oban
  worker that delegates `perform/1`, so a job an old node enqueues during a
  rolling deploy still runs. The next pin deletes both under `### Breaking`.
- The products ship a migration that renames stored
  `oban_jobs.worker` `Lagrange.Effects.Workers.RunEffect`, plus its
  contraction in the next release.
- The prune schedule keeps its pinned
  `worker_module_name(Lagrange.Effects.Run.AshOban.ActionWorker.Prune)`
  (`effects/run.ex:62`), so its stored jobs need no rename.
- The resource DSL's `effects do` section keeps its name. It declares
  side effects, and the outbox delivers them.
- Spec ids stay.

## Non-Goals

- Renaming the `effect_runs` table.
- Renaming the `effects` Oban queue: products list it in their queue config.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None.

## Impact

The rename touches 21 Lagrange files, 9 in axonn and 1 in Reelsberry.
The stored worker name needs a two-release migration.

## Consumers

- axonn and Reelsberry: both run declared effects. axonn ships the migration
  pair in `adopt-the-framework-names-and-config-keys`, Reelsberry in
  `register-the-product`.

Cost: a rename plus one migration pair per product. Escape hatch: the
alias module for one pin.
