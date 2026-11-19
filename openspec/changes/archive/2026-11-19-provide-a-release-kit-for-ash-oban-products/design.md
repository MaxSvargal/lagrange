## Context

RESHER is the first Ash and AshOban product on Lagrange to serve a staging.
Its release module, health controller and gate tools were written in the
product on 2026-11-13 and 2026-11-14 while the platform had no answer.
Facts, MEASURED 2026-11-14 in `resher-wt/land-1114i`:

- `Resher.Release` started the app offline with Oban `plugins: false`;
  `AshOban.config/2` requires `:cron` or the `Cron` plugin at build time and
  raised "Must configure cron". The working setting is `testing: :manual`,
  which leaves the config whole and drops queues, plugins and leadership
  after that check.
- The version-table read had to avoid `Ecto.Migrator.migrations/1`: it
  creates `schema_migrations`, and the app role has no create right.
- `/healthz` must be 503 on pending migrations (`keep-a-served-staging-database-watched`,
  D1, which asks every product for it and offers `serve.pending` as the
  platform-side backup).
- `mix prepush` was a mix alias; `Gatehouse.Gates` records a pass only for a
  gate it runs, so a product alias must end with `gatehouse.passed.record`
  (`testing/FR-1191`). Nothing checked that it did.
- `ResherGates.Ceilings` fails a ceiling raised against the base; the
  readonly gate lets only a commit that touches a single change directory
  through as a person's.

## Goals / Non-Goals

Goals: a product with the Ash and AshOban stack ships a release module of
tenant commands only; an alias gate cannot silently skip its record; a
person raises a ceiling without a bypass, while an agent still cannot.

Non-goals: see the proposal. The probe stays in `keep-a-served-staging-database-watched`.

## Reuse record

- `LagrangeApp.*` (`packages/lagrange_app`): home of the kit; no release or
  health module exists there today. Looked at: `LagrangeApp.Env`,
  `LagrangeApp.Config`, `LagrangeApp.Wiring`; none starts an app.
- `Gatehouse.Gates.record_commit/3` and `Mix.Tasks.Gatehouse.Passed.Record`
  (`testing/FR-1191`): the record itself, reused unchanged. The new check
  only verifies that the alias reaches it.
- `Gatehouse.Ceiling` (`packages/gatehouse/lib/gatehouse/ceiling.ex`) is the
  memory watchdog (`verification/FR-1179`) and is NOT reused; the ratchet
  ceilings of a product (`docs/agents/ceilings`) get a new `Gatehouse.Ceilings`,
  extracted from the RESHER module of that name.
- `Gatehouse.OpenSpec.Approve` person resolution and trailers
  (`Approved-By`, `Person`): reused for who counts as a person.
- `deployment/FR-387` to `FR-389` draft: the probe, repair and watch; this
  change calls none of them and duplicates none.

## Decisions

### D1. `testing: :manual`, not `plugins: false`

`start_offline/2` merges `[testing: :manual]` over Oban and `[server: false]`
over the endpoint, after `Application.load/1` and only when the app is not
started (a started app keeps its settings). The product passes extra
overrides for its own parts. A fixture product with a cron trigger
grades it; the scenario that sets `plugins: false` is kept as the
documented failure, so a later "simplification" is caught.

### D2. A count that cannot write

One `select version from schema_migrations`, a `Path.wildcard` over the repo's
migration paths and a set difference. A missing table (`undefined_table`) is
every version. Migration paths come from the repo's `priv` path by default and
from `config :lagrange_app, LagrangeApp.Release, migration_paths: [...]`
for a product that has several. `Application` env is read in the package's
Config module only (`package_surface`).

### D3. One answer for the plug and the expression

`LagrangeApp.Health.check/1` returns `{status, body}`; the `Plug` only encodes it
and adds the version header. `serve.pending` of `keep-a-served-staging-database-watched`
can call `LagrangeApp.Release.pending_migrations/1` and a product can
mount the plug as `/healthz` with one `forward`. A reason string is a fixed
vocabulary of three so an alert can group by it. A product's extra checks
(storage, queues) belong to its readiness route, not here.

### D4. The alias check reads `Mix.Project.config()[:aliases]`

`mix gatehouse.alias.check` names gates from the hook's list (`prepush`, plus
the `gates:` entries of `.gatehouse.exs` that the hook reads), resolves each
alias in the product and compares the last element. It runs as a
`precommit` step with the fix text "add `gatehouse.passed.record GATE` as the
last element". An alias that is a function cannot be inspected, so it fails
with the same text: wrapping it in a list is the fix.

### D5. A person's raise is a commit shape, not a directory

`Gatehouse.Ceilings` (new) holds `raises/2`: it walks `base..head`, and a raise
is allowed when a commit in the range has the trailers of
`verification/FR-1277`, touches only the ceiling file, and the new value is
at most the trailer's NEW. Because the check reads the range and not the
branch name, a detached checkout of `main` at the pushed head sees the
same commits and gives the same answer. The readonly gate of a product
skips ceiling files for that commit shape and for no other. This does not
loosen an agent: the task refuses `:agent` and `:runner` actors, a
hand-written trailer is checked against the person list below, and a
commit that adds any other file fails.

Who is a person: the `Person:` trailer must name an email listed in the
product's `.gatehouse.exs` `persons:`; the list lives in a file the agent's
readonly list protects. This is the same level of trust `Approve` has
today; a signed commit would be stronger and is an open question.

### D6. Enforcement mechanism

D1 to D3: tests in `lagrange_app` against a fixture product; `api.snapshot`
and `surface.baseline` pin the functions. D4: the `precommit` step. D5:
the ceiling check in `precommit` and in the detached prepush, so a forged
or widened raise fails in the same place a real one is judged.

## Risks

- A product with a started app calls `start_offline/2` and gets its own
  settings: documented, graded by the `already started` scenario of the task
  tests, no silent override.
- The alias check rejects a function alias: a one-line fix in the message.
- The person list is a new config; a product without it accepts no raise,
  which is the safe default.
