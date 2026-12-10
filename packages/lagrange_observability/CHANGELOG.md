# Changelog

## Unreleased

- Declared web experiments derive `lagrange.experiment.enrolled.count` and `lagrange.experiment.goal.count`, tagged by experiment, variant and goal (`observability/FR-047`). `Lagrange.Observability.totals/2` sums a counter across nodes per tag set.
- `Lagrange.Observability.Telemetry` is the metric list a dashboard mounts:
  Phoenix, the VM, the repo's queries, every derived metric and the `metrics/0`
  of each `telemetry_modules` module (`platform/FR-094`). A product deletes its
  own `Telemetry` module and its child.
- `HostDrift` reads `/var/lib/<product>/drift.json` by default, where the
  `drift` role writes it; `:drift_path` still overrides.

### Breaking

- `lagrange_observability/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `Lagrange.Observability.Kernel`, declared `always:` in the package's
  `lagrange_extensions` app env, starts `Lagrange.Observability.Supervisor`;
  the kernel no longer names it. Operator notifications read
  `config :lagrange_kernel, Lagrange.Accounts.Notification.Telegram`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Observability.Declarations.flow/1`,
  `Lagrange.Observability.Declarations.reset/0`,
  `Lagrange.Observability.FunnelEvent.record/1` and
  `Lagrange.Observability.WallRecorder.codes/0`.
