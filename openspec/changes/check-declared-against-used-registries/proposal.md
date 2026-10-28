## Why

Registries rot the way the surface baseline did. Today's cases:

- workers in `lagrange_platform` (two passkey-expiry workers and the
  `ApiIdempotencyKey` and `Asset` cron triggers) run on
  `hosting_reconcile`, a queue the hosting product owns, so a product
  without hosting never drains them (`give-platform-sweeps-their-own-queue`
  fixes them; nothing stops the next);
- config keys set but never read, and read but never set, pass silently;
- environment variables read in `runtime.exs` with no entry in the env
  template, or listed and never read;
- test files whose subject module was deleted keep passing against
  nothing, or fail far from the cause.

`Gatehouse.Graph` reports unused exports but never fails, and source rules
in gatehouse hold only `shell.ex`.

Depends on: `fail-the-gate-on-stale-rows` (baselines here are held the
same way), `give-platform-sweeps-their-own-queue` (the queue misuse is
fixed first, so the baseline starts empty), `read-config-not-os-env` (env
reads are in `runtime.exs` only, so one file is the env registry).

Overlap: `report-complexity-ceilings` counts `config_keys` and `env_vars`
per package; this change checks each key, and the counts stay as a size
ratchet. The `claude/ops-dedupe` session (Lagrange `5873aba8`) moves graph
and gate glue into gatehouse; the adapters plug into the gatehouse step
it leaves, not into `ops/`.

## What Changes

- **One gatehouse step, `registries`, with one adapter per registry.**
  Each adapter returns `declared` and `used` sets of keys and their
  locations; the step reports `declared, never used` and `used, never
  declared`, writes a baseline per repo, and fails on a row not in the
  baseline (report first, then ratchet, like the others).
- **Adapters, the four that would have caught today's cases:**
  - Oban queues: declared = the queues each extension's config lists;
    used = each worker's `queue:`. A worker on a queue only another
    extension declares fails, naming both.
  - Config keys: declared = keys set in `config/*.exs` and in each
    package's defaults; used = `Application.get_env`,
    `Lagrange.Config.get_env` and `compile_env` reads.
  - Env vars: declared = the product's env template; used =
    `System.get_env`/`fetch_env!` in `config/runtime.exs`.
  - Test subjects: a test file whose `describe` or module name names a
    module no longer compiled.

## Non-Goals

Skipped, with reasons:

- Ash actions with no caller: actions are reached through code
  interfaces, AshJsonApi, AshAdmin and policies by name; false positives
  would outnumber finds.
- Gettext msgids: `mix gettext.extract --check-up-to-date` already does
  it; products wire that.
- Templates and static assets: no current case; `phx.digest` reports
  missing assets.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-307` (declared and used registry keys agree,
  or the difference is baselined).

## Impact

`packages/gatehouse` (the step and four adapters), `.gatehouse.exs`
(adapter settings per repo), a `registries.baseline` per repo. Metric:
rows in `registries.baseline`; ratchet: only shrinks, stale rows fail
(`testing/FR-303`).

## Consumers

- axonn and Reelsberry: enable the step; their first run writes a
  baseline.

Cost: one step, four adapters. Escape hatch: a baseline row.
