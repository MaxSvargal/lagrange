## 1. Remove

- [x] 1.1 Delete `Lagrange.Effects`, `Lagrange.Effects.Outbox` and `Lagrange.Effects.Workers.RunEffect` under `### Breaking`, after axonn and Reelsberry ship both migrations. Verify: `git grep "Lagrange.Effects\b" -- packages` names only the CHANGELOG, the migration templates, `20261016182700_retire_prune_workers.exs` and the pinned prune worker name; `mix gatehouse.api` passes.
