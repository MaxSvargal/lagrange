## Why

The standard connection only counts once both products use it. Reelsberry and Axonn also differ in ways that are accidents rather than facts: the product module is `Reelsberry.Product` in one and `Axonn.Builder` in `build/builder.ex` in the other. Root `mix.exs` is 108 lines against 356, contexts live at the root against `ops/contexts.exs`, Reelsberry has no health plug, and each product holds its own telemetry and data export controller. Axonn also carries leftovers from its move: 500M of untracked `packages/axonn_*`, stale `.foundry` records, one-shot rename scripts and 19 diverged doc copies.

Depends on: `standardize-the-product-connection`, and `state-the-public-surface` for the reset ceilings.

## What Changes

- **Reelsberry moves first, then Axonn,** through `mix lagrange.upgrade`, including both deploys.
- **One product shape.** Accidental departures become `Wiring` findings: the product module's name and path, contexts location, agent doc, `Repo` options and `Application` extras. **BREAKING** for a product that departs without a recorded reason.
- **The platform owns three things both products wrote.** Health plug, data export controller and telemetry metrics move to platform packages, and both products use them.
- **Axonn is cleaned up.** Leftovers, one-shot scripts, duplicate ADRs and diverged doc copies leave, and renamed-worker shims leave after a production check. Its specs that restate platform requirements are compared, and duplicates go.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: the standard product shape, and what the platform owns for a product.

## Impact

- `lagrange_kernel`: `Lagrange.Product.Wiring`, the starter.
- `lagrange_web_kit`: health plug and export controller. `lagrange_observability`: telemetry metrics.
- Reelsberry: config, `Application`, test helper, health, export controller, telemetry, `ops/caddy`.
- Axonn: everything in the moved task list, `Axonn.Builder`, `ops/contexts.exs`, `CLAUDE.md`, `Repo`, its docs and specs, and cleanup paths.
- Production hosts for both products, by deploys.

## Non-Goals

- Moving Axonn's API controllers (912 lines), its run inspection tasks (444 lines), `ColdStart`, gateway routers or release steps. Each has one user, and a second product has not asked. They stay until one does.
- Moving Axonn's `design*`, `studio*` or `axonn-admin` specs, which describe the product.
- Tooling copies in `ops`, which are `keep-one-copy-of-the-tooling`.
- Changing facts that differ on purpose: app count, extensions, endpoints, Oban queues.
- Deleting `spikes/` before the owner decides on `add-native-clients`.

## Consumers

- Reelsberry.
  Cost: one upgrade, two deploys, its health route and its export controller replaced by the platform's.
  Escape hatch: a recorded `Wiring` reason keeps a departure.
- Axonn.
  Cost: its pin moves 12 commits or more, and a production rename over two deploys.
  Escape hatch: each deploy waits for its owner's go-ahead, and the first deploy keeps the old names.
