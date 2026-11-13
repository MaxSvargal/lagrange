## Why

A package that wants others to add to it (a notification channel, a report kind, a screen section, a startup check) has two ways today, and both lose:

- It reads a list from application env, `Application.get_env(:app, :channels)`, and every product copies the line into its config. A package added to the product does not appear until someone edits the list, and a package removed leaves its name behind.
- It grows `Lagrange.Extension` by one callback (`platform/FR-072`). The contract is a product-to-package one with a fixed set of callbacks; each new callback touches the behaviour, the loader and every extension's docs, and the in-flight `let-extensions-contribute-routes-and-setup` already adds six.

The first consumer, RESHER, counted on 2026-11-14: 72 of its 160 open plans register something through `config :resher`, with 133 distinct keys, and 20 files in `lib` read such a key. Each key is a point where one area lets another add to it.

## What Changes

- A **contribution point** is a module that says "other modules may add to me": `use Lagrange.Contribution.Point, name: :notifications_channel, behaviour: Mod`.
- A **contribution** is a module that adds to a point: `use Lagrange.Contribution, to: :notifications_channel` (with an optional `order:`). It is checked against the point's behaviour when it compiles.
- `Lagrange.Contribution.for(point)` returns the contributing modules of every loaded application, in a stable order. No application env is read and no product config line is needed.
- `mix lagrange.contributions` prints every point with its contributions. `--check` fails on a contribution to a point no loaded application declares, on two points with one name, and on a contribution that does not implement its point's behaviour.
- The extension is named "contribution", not "port": `LagrangeApp.Port` already means the choice of an adapter with a stub in tests (`testing/FR-056`), and one word for two meanings confuses an agent.

## Non-Goals

- Replacing `Lagrange.Extension`. A package still brings children, queues and migrations to a product through it; a contribution is for one package adding to another's point.
- Choosing an adapter. That is `LagrangeApp.Port`, with one module serving a name.
- Product configuration. A value an operator sets per deployment stays in application env through its package's config module.
- Ordering across points, priorities between products or a runtime plug-in system. The set is fixed when the release is built.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-258` (a point and its contributions), `platform/FR-259` (a contribution meets its point) and `platform/FR-260` (the inventory and its check).

## Impact

- `packages/lagrange_resource`: `Lagrange.Contribution`, `Lagrange.Contribution.Point`.
- `packages/lagrange_kernel`: the boot check and `mix lagrange.contributions`.
- Packages: a package that reads a list from env may move to a point. The first move is its own change.

## Consumers

- RESHER: `lib/resher_web/shell/area_states.ex` reads `Application.get_env(:resher, :area_states, AllAvailable)`, one of the 20 files that read a registry from config; it becomes a point whose contributors are the areas.
- Lagrange payments: `packages/lagrange_payments/lib/lagrange_payments/provider.ex` lists providers from a fixed `@real` list plus an env override, so a second package cannot add a provider.

Cost: two small modules, one mix task, one boot check.
Escape hatch: a package keeps its env list; points and env lists coexist.
