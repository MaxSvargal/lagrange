## Why

Every `mix` command at the repository root pays a fixed start cost
before its task runs, and the gates start many of them. Part of that
cost is work a no-op compile should not do (MEASURED 2026-11-05, load
11 to 21, 3 runs each):

- `elixir -e ':ok'` takes 0.20 s; `mix help compile` 0.77 s;
  `MIX_ENV=test mix compile` with nothing to compile 4.2 to 5.5 s wall
  and 6.9 s of user and system CPU (medians).
- A no-op compile rewrites, in each of the 23 path packages,
  `compile.boundary_modules`, `compile.boundary_references` (2.4 MB for
  `lagrange_kernel`) and `compile.boundary_view_v2`, and then
  reconsolidates 38 protocols into
  `_build/test/lib/lagrange_workspace/consolidated`, every run.
- Run in pairs at load 21, a no-op compile took 4.59 s and 7.33 s of
  CPU, and `mix compile --no-protocol-consolidation` 3.01 s and 4.85 s
  (medians of 3): the reconsolidation alone costs about 1.6 s of wall
  and 2.5 s of CPU per root `mix` command.
- The catch ledger counts 326 `precommit`, 118 `openspec.check` and 57
  `prepush` runs on 2026-11-05, each at least one root `mix` start;
  agents' own `mix` commands add to that.

## What Changes

- Find which write makes Mix see a changed dependency on a no-op
  compile (the Boundary compiler's manifests are the first suspect,
  `elixir_make` in `muontrap` the second) and stop it, by configuration
  or a pinned upstream fix, so a no-op compile writes nothing under
  `_build/` and consolidates nothing.

## Non-Goals

- A resident BEAM for hooks. The per-tool-call hooks
  (`precommit.sh`, `scoped-tests.sh`) take 0.02 to 0.04 s on a no-op
  input and start no BEAM; only a commit starts `mix precommit`.
- Rust. Nothing here is CPU in Lagrange's code.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1053`.

## Impact

- `lagrange_ops`: a test over the workspace build; the fix lands in the
  root `mix.exs`, the packages' `mix.exs` compiler lists, or `mix.lock`.

## Consumers

- Axonn, Reelsberry, RESHER: no edit; a product that uses Boundary gains
  the same fix by taking the same dependency version. Cost: none.
