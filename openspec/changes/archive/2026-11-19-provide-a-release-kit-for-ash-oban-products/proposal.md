## Why

Three defects of one day in the product RESHER (an Ash, AshOban and Phoenix
app on Lagrange) were each solved by hand in the product. Each will hit
every product that runs the same stack, so the platform should hold the
fix once. Numbers are MEASURED 2026-11-14 from the RESHER checkout
`resher-wt/land-1114i` and the orchestrator's log of the day.

1. **A one-off release command failed on staging.** `Release.run/2` started
   the app offline with Oban `plugins: false`. `AshOban.config/2` then
   raised "Must configure cron" and every one-off command (create a tenant,
   invite an admin) failed on the served staging: 1 staging outage of the
   admin commands. The product fix is Oban `testing: :manual`. The product
   also hand-rolls `start_offline`, the offline settings, the migrate
   with the owner role, a read-only pending-migrations count (`Ecto.Migrator.migrations/1`
   creates the version table, which the app role lacks the right to do)
   and a `/healthz` that must answer non-200 on pending migrations. Those
   are about 77 lines in `lib/resher/release.ex`, 60 in
   `lib/resher/platform/health.ex` and 24 in
   `lib/resher_web/controllers/health_controller.ex`.
2. **A green server prepush left no pass.** RESHER's `mix prepush` is a mix
   alias that did not end with `gatehouse.passed.record prepush`. No
   `_build/prepush.passed` existed, the trunk pre-push hook refused the
   push, and `mix gatehouse.passed.import` found nothing: 1 blocked
   landing. Nothing warned about the missing step before the push.
3. **A person could not raise a ceiling.** A ceiling raise is a person act
   (`ResherGates.Ceilings` fails a raise and says only a person raises), but
   the product's gates accept a person's approval commit only inside one
   change directory (about 25 lines of `approved_only?/3` in
   `tools/gates/readonly.ex`), and a commit on `main` still has to pass
   prepush in a detached checkout, where the raise reads as an agent's.
   A person had to bypass the hook: 1 blocked person act.

The probe of a served row's health is already specified by the approved draft
`keep-a-served-staging-database-watched` (`deployment/FR-387`: a
non-200 on `serve.health_path` is red; FR-388, FR-389). This change adds no
probe. It supplies the product-side half that draft expects of every
product: the handler that answers 200 only when the database answers and
every migration is applied, and the read-only count its `serve.pending`
expression calls.

## What Changes

- **A release kit in `lagrange_app`** (`deployment/FR-390`, `FR-391`,
  `FR-392`). `LagrangeApp.Release.start_offline/2` starts a product for a
  one-off command with Oban in `testing: :manual` and the endpoint not
  serving, so AshOban's cron check passes and no queue, plugin or cron runs.
  `LagrangeApp.Release.pending_migrations/1` counts unapplied migrations
  with a read of `schema_migrations` only. `LagrangeApp.Health` answers the
  health contract: 200 only when the database answers and no migration is
  pending, otherwise 503 with a machine-readable reason.
- **A gate that is a mix alias records its pass** (`testing/FR-1286`).
  A gate check fails loudly, naming the alias and the missing
  `gatehouse.passed.record GATE` step, when a gate that the pre-push hook
  reads is a mix alias that does not end with it.
- **A person raises a ceiling** (`verification/FR-1277`).
  `mix gatehouse.ceiling.raise` run by a person writes one commit with
  trailers; the ceiling gates and the detached prepush of `main` accept
  exactly that raise and nothing wider; an agent's actor is refused.

## Non-Goals

- The probe, the repair on converge and the red verdict: they stay with
  `keep-a-served-staging-database-watched` (`deployment/FR-387` to `FR-389`).
- Running the product's migrations as the owner role (`MIGRATION_DATABASE_URL`)
  or its tenant commands: they stay in the product.
- Making a product's pre-push read anything but the recorded pass.
- Letting an agent, the runner or the orchestrator raise a ceiling or approve
  one. The raise path is a person act.
- A ceiling that is loosened for the agent's own branch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-390`, `deployment/FR-391`, `deployment/FR-392`.
- `testing`: ADDED `testing/FR-1286`.
- `verification`: ADDED `verification/FR-1277`.

## Impact

- `packages/lagrange_app`: `LagrangeApp.Release`, `LagrangeApp.Health`
  (a function and a `Plug`), usage rules, `api.snapshot`.
- `packages/gatehouse`: a check for alias gates beside
  `mix gatehouse.passed.record`; `Gatehouse.Ceilings` and a task
  `mix gatehouse.ceiling.raise`; the pre-push hook message.
- `packages/gatehouse_openspec`: the person check shared with
  `Gatehouse.OpenSpec.Approve`.
- A product that adopts the kit deletes its own copy; adoption is the
  product's change and is not forced.

## Consumers

- RESHER `lib/resher/release.ex`, `lib/resher/platform/health.ex` and
  `lib/resher_web/controllers/health_controller.ex`: replaced by calls to the kit.
  Cost: the product keeps a thin `Release` for its tenant commands. Escape
  hatch: the product keeps its own handler; the probe of `deployment/FR-387` reads only the status code.
- RESHER `tools/gates/readonly.ex` and `tools/gates/ceilings.ex`: the
  approval-commit exemption and the raise rule move to `Gatehouse.Ceilings`.
- Axonn and Reelsberry `mix.exs`: their gate aliases are read by the new check.
  Cost: a product with an alias gate that omits the record step goes red on its next
  precommit, with the fix in the message. Escape hatch: none needed; the
  fix is one line.

## Metric

- One-off release commands that fail on a served staging for an AshOban
  cron reason: from every one on 2026-11-14 (create tenant, invite
  admin) to 0, graded by a test that boots a fixture product with a cron
  trigger and runs a command offline.
- Landings blocked because an alias gate left no pass: from 1 to 0, graded by
  the check failing the fixture alias before any push.
- Person acts that need a hook bypass: from 1 to 0 (a ceiling raise lands
  through the path).
- Product lines that a second product does not have to write: about 186 of
  the 363 lines in the four RESHER files (`release.ex` 153, `health.ex` 104,
  `health_controller.ex` 24, `readonly.ex` 82), counted by line range on
  2026-11-14: 77 + 60 + 24 + 25.
