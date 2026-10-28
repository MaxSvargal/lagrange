# Changelog

## Unreleased

### Breaking

- `Lagrange.Effects.Run` is `Lagrange.Outbox.Run`, with `prune_cutoff/0`; the
  `effect_runs` table and the `effects` queue keep their names
  (`platform/FR-021`).
- The run retention age is read from
  `config :lagrange_platform, Lagrange.Outbox, retention_days:`, no longer
  under `Lagrange.Effects` (`platform/FR-026`).

### Deprecated

- `Lagrange.Effects` is `Lagrange.Outbox`, and `Lagrange.Effects.Outbox` is
  `Lagrange.Outbox` too: list `Lagrange.Outbox` in
  `config :lagrange_platform, ash_domains:` and set
  `config :lagrange_resource, effects_outbox: Lagrange.Outbox`. Both old
  modules delegate until the next version, which removes them.
- `Lagrange.Effects.Workers.RunEffect` is `Lagrange.Outbox.Workers.RunEffect`.
  The old worker runs the jobs stored under its name until the next version.
  Copy `priv/templates/migrations/move_jobs_to_the_outbox_worker.exs` into
  the product's migrations with this version, and
  `move_the_old_slot_jobs_to_the_outbox_worker.exs` one release later,
  renaming `MyApp.Repo` to the product's repo. Roll back to an older version
  only after running the first one's `down`.
