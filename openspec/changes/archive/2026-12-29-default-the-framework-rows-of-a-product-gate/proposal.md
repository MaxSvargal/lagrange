## Why

A product author who turns on Gatehouse's source rules has to tell the gate
where the framework's own files and modules are, by relative path into the
dependency. Only the framework knows those facts, and the paths break when
`LAGRANGE_PATH` moves the checkout.

Read on 2026-11-21 at Axonn main 3c750c545:

- `axonn@3c750c545:.gatehouse.exs:1` computes `lagrange = System.get_env("LAGRANGE_PATH") ||
  Path.expand("deps/lagrange", __DIR__)` for the rows below.
- `axonn@3c750c545:.gatehouse.exs:139-145`: `http: {Lagrange.Http, <path to
  packages/lagrange_kernel/lib/lagrange/http.ex>}`
  (`Gatehouse.SourceRules.OutsideCalls`).
- `axonn@3c750c545:.gatehouse.exs:146-155`: `owner: [module: Lagrange.Owner, file: <path to
  packages/lagrange_resource/lib/lagrange/owner.ex>, key: :axonn_owner]`
  (`Gatehouse.SourceRules.OwnerLookup`, `testing/FR-029`). Only `key:` is
  Axonn's.
- `axonn@3c750c545:.gatehouse.exs:156-160`: `stages: [runner: Lagrange.Engine.StageRunner,
  supervisor: Lagrange.Engine.StageSupervisor, stop:
  "Lagrange.Engine.Test.stop_started_by"]` (`Gatehouse.SourceRules.StageKills`).
- `axonn@3c750c545:.gatehouse.exs:161-166`: `hygiene: [rows: LagrangeGen.TestHygiene, ...]`.
- `axonn@3c750c545:.gatehouse.exs:129-131`: an `exclude:` regex over the test-kit package
  paths.
- `axonn@3c750c545:.gatehouse.exs:178`: `openspec: [upstream: [lagrange]]`; Reelsberry
  writes `upstream: [System.get_env("LAGRANGE_PATH") || "deps/lagrange"]`
  (`reelsberry:.gatehouse.exs:52`).

About 45 of Axonn's 180 lines are framework facts. The rules read them from
product config because Gatehouse names no framework, and nothing lets the
framework hand them over.

## What Changes

- **An extension can supply defaults for other sections**
  (`gates/FR-067`). A module under `extensions:` that exports `defaults/0`
  returns a keyword of sections. They sit between Gatehouse's own defaults
  and `.gatehouse.exs`, merged key by key, so a product's own key wins and
  a nested key such as `owner: [key:]` keeps the rest of the default row.
  `mix gatehouse.config --explain` names the extension as a value's source.
- **Lagrange hands over its rows.** `LagrangeGen.GateDefaults` returns the
  `http`, `owner` (module and file), `stages`, `hygiene` rows and the
  test-kit `exclude` of `source_rules`, and `openspec: [upstream:]`, with
  each path computed from `Mix.Project.deps_paths/0`, so it follows
  `LAGRANGE_PATH`. `mix lagrange_gen.install` adds it to `extensions:`.
- A product writes `owner: [key: :axonn_owner]` and nothing else of these.

## Non-Goals

- `ash_codegen: [projects:]`: which product app runs which package's
  codegen is the product's choice; `ship-kit-assets-migrations-and-release-steps`
  derives it.
- Product rules (`Ops.Gates.ProductRules.*`) and their rows.
- The settings schema itself: `declare-gatehouse-settings-in-one-schema`.
  When it lands, the extension layer becomes one more source in its
  precedence (its design D4), with no change to the rows.
- Naming Lagrange inside `gatehouse`: the defaults live in `lagrange_gen`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `gates/FR-067` beside `gates/FR-036` to `gates/FR-040`.

## Impact

- `gatehouse`: `Gatehouse.Config` merge, `Gatehouse.Config.Section`'s
  optional `defaults/0`, `mix gatehouse.config --explain`.
- `lagrange_gen`: `LagrangeGen.GateDefaults` and the installer line.
- Axonn and Reelsberry `.gatehouse.exs`.

## Consumers

- Axonn, through `axonn@3c750c545:.gatehouse.exs:139-166` and `:178`.
  Cost: one `extensions:` entry; about 45 lines deleted.
  Escape hatch: any key written in `.gatehouse.exs` wins over the default.
- Reelsberry, through `reelsberry:.gatehouse.exs:52`.
  Cost: the same entry.
  Escape hatch: the same.
