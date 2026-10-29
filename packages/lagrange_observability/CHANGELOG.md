# Changelog

## Unreleased

### Breaking

- `Lagrange.Observability.Kernel`, declared `always:` in the package's
  `lagrange_extensions` app env, starts `Lagrange.Observability.Supervisor`;
  the kernel no longer names it. Operator notifications read
  `config :lagrange_kernel, Lagrange.Accounts.Notification.Telegram`.

- Removed, as nothing in Lagrange or its products calls them:
  `Lagrange.Observability.Declarations.flow/1`,
  `Lagrange.Observability.Declarations.reset/0`,
  `Lagrange.Observability.FunnelEvent.record/1` and
  `Lagrange.Observability.WallRecorder.codes/0`.
