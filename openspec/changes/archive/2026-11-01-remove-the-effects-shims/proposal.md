## Why

`rename-effects-to-outbox` kept `Lagrange.Effects`, `Lagrange.Effects.Outbox`
and `Lagrange.Effects.Workers.RunEffect` for one pin, so a product still
boots and runs the jobs an old node stores under the old worker name during
a rolling deploy. Their `@deprecated` dates say 2026-12-31.

## What Changes

- Delete the three shims under `### Breaking` in
  `packages/lagrange_platform/CHANGELOG.md`, and the `Effects` context of
  `ops/contexts.exs`.

## Non-Goals

- The pinned prune worker name
  `Lagrange.Effects.Run.AshOban.ActionWorker.Prune`: its stored jobs keep it.
- The migration templates: a product copies them, and they name the old
  worker by string.

## Impact

`packages/lagrange_platform`. Depends on axonn and Reelsberry shipping both
migrations from `priv/templates/migrations` (axonn
`adopt-the-framework-names-and-config-keys`, Reelsberry
`register-the-product`).
