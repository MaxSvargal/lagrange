## Why

The kernel's development env file (`platform/FR-227`,
`packages/lagrange_kernel/priv/config/dotenv.exs`) loads the project's
`.env` in every environment but production, so in `:test` too, and from a
worktree it falls back to the main checkout's file. A test then passes on a
developer's machine because of a setting in their `.env`, and fails on a
gate host that has none.

## Evidence

- 2026-11-23, Axonn
  `apps/axonn/test/promoted/prewarm_a_beam_sandbox_from_the_host/beam_prewarm_config_test.exs:42`
  passed on the Mac and failed on host 217 in a pin-bump prepush: the beam
  binds are computed only when `LAGRANGE_SANDBOX_MECHANISMS` is set, which
  the developer's `.env` did. With an empty `.env` in the worktree it failed
  on the Mac too. Fixed in the test (Axonn 5ca410838); the cause stays.
- Axonn's `config/runtime.exs` already says the suite's settings are
  `config/test.exs`'s, and `config/config.exs` drops `AXONN_DB_*` read from a
  file in `:test`: the product works around the loader one variable at a
  time.

## What Changes

- **A test run reads no setting from a `.env` file (`platform/FR-337`).**
  In `:test` the development env file sets no variable. The variables of
  the shell that runs the suite are unchanged.
- **A run that calls real services still finds the developer's keys.** The
  file reading moves into one kernel function; the development env file
  calls it outside `:test` and production, and a task that runs real model
  calls (a product's `test.live`) calls it before its suite starts.

## Non-Goals

- No change outside `:test`: `platform/FR-227/S1` holds for development.
- No new allowlist of variables.

## Capabilities

### New Capabilities

- `platform/FR-337`: a test run reads no setting from a `.env` file.

## Impact

`packages/lagrange_kernel` (the env file and a loader function), the live
test task of each product that has one.

## Consumers

- Axonn and Reelsberry: their unit suites stop seeing `.env`; a test that
  depended on it fails on the Mac as it already does on the gate host, and
  is fixed in the test. Axonn's `test.live` calls the loader.
  Cost: a pin bump and the tests it exposes.
  Escape hatch: export the variable in the shell for one run.
