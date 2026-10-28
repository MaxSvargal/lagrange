## Why

The product repository's change `split-the-framework-into-its-own-repo`
moved the framework here and is its record: proposal, design, tasks and
evidence. Its deltas against the framework's capabilities were never
applied: this repository's `openspec/specs/` were cut from the product's
specs before that change was archived, and the product then dropped those
deltas because the capabilities had left. This change lands them here, so
the framework's specs say what the split decided.

## What Changes

- `platform/FR-011` (the `sdk/` tree) is replaced by one package tree whose
  roles in `ops/layers.exs` limit what each package may depend on.
- New: `platform/FR-055` (no framework or platform code in an app, and a
  package owns its migrations), `platform/FR-056` (no package reaches
  outside the package tree), `platform/FR-057` (the framework carries no
  product name) and `platform/FR-067` (a package names only modules its
  production dependencies define).
- `testing/FR-022` adds that a test needing the product is a product test of
  the framework's use, and that an app test carries no framework id.
- Every other modified requirement renames `Axonn.*`, `axonn_*` and `sdk/`
  to the `Lagrange.*`, `lagrange_*` and `packages/` names the code already
  carries. No behaviour changes.

## Non-Goals

- Changing package code. Every rule here already holds; the change's
  graders prove it.
- Archiving or editing the product's change; the product does that.
- Renaming product modules a requirement names as product (`Axonn.Design`,
  `Axonn.Hosting`, `:axonn`), or `axonn_kit`, which is history.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `FR-011` replaced; `FR-055`, `FR-056`, `FR-057`, `FR-067`
  added; renames elsewhere.
- `testing`: `FR-022` gains S4 to S6; renames elsewhere.
- `accounts`, `admin-console`, `assets`, `deployment`, `engine`,
  `metering`, `model-access`, `tenancy`, `verification`, `web-shell`,
  `webhooks`: renames only.

## Impact

- `openspec/specs/` for the thirteen capabilities above.
- `ops/test/promoted/split_the_framework_into_its_own_repo/`: the graders,
  kept as daily tests.
- `ops/baselines/unlinked_scenarios.baseline`: rows for the old FR-011's
  scenarios leave; rows for the scenarios the product grades arrive.
