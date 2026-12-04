## Why

Axonn pushes 1128b and 1128c to the 217 ci mirror (2026-11-28) went red
on five causes that sit in the platform, not in the behavior a gate
grades. Each one turns a push red or costs alone reruns on every
prepush that meets it:

- Axonn's scope hook test (`AxonnWeb.Live.ScopeHookTest`, line 120) counts four tenant reads where it
  expects two: `Lagrange.Billing.PeriodStanding.of/2` and
  `Lagrange.ModelAccess.Images.choices/1` and `settings/1` each read the
  tenant again from its id while the caller already holds it. The row
  sits on Axonn's main failures ledger since 2026-11-26.
- The `studio_shell` journey fails under load and passes alone:
  `Lagrange.TestKit.Journey.Runner` calls `close_sessions()` and starts
  the next act while the LiveViews it allowed are still stopping, so
  they touch a sandbox owner that is gone.
- `product_repeat` (`Gatehouse.Tests.Repeat`) runs seeds side by side
  without `--no-compile`; each seed's compile runs
  `Phoenix.LiveView.ColocatedAssets.compile/0`, which removes and
  rewrites the shared `index.js`, and a seed fails with `File.Error`
  (enoent) before it runs a test. Seen in 1127h and 1128c.
- The overload rerun of `affected_platform` (heavy run, "rerunning it
  once") printed nothing and used no CPU for 30 minutes in 1127i,
  1127k and 1128c, until the heavy run's watchdog killed it (exit 124).
  The child waits on something before its first lane; the cause is not
  yet named.
- `heavy_run` and `host_rehearse` tests read the real Docker VM's free
  space through `packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex:29`, so a host disk under
  the 3 GB floor turned eight unit tests red in Lagrange prepush 1128k.

## What Changes

- `PeriodStanding.of/2`, `Images.choices/1` and `Images.settings/1`
  accept a loaded tenant as well as an id and read nothing more when
  given one; the scope hook passes the tenant it holds. The ledger row
  goes when the test passes.
- The journey runner waits for every LiveView it allowed to stop
  (monitor and receive `:DOWN`, bounded) after `close_sessions()` and
  before the next act or test exit.
- `product_repeat` compiles once before it starts the seeds and runs
  each seed with `--no-compile`.
- The overload rerun logs each phase before its first lane (lock
  taken, seat chosen, compile started), so the next hang names its
  wait; the fix for the named wait follows in this change. Its quiet
  watchdog drops from 30 to 10 minutes for the rerun only.
- `DockerDisk` takes its free-space reader as an option; the heavy run
  and rehearse tests pass one, and only one test reads the real VM.

## Impact

`packages/lagrange_billing/lib/lagrange/billing/period_standing.ex`,
`packages/lagrange_model_access/lib/lagrange/model_access/images.ex`,
`packages/lagrange_test_kit_web/test_kit/lagrange/test_kit/journey/runner.ex`,
`packages/gatehouse/lib/gatehouse/tests/repeat.ex`,
`packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex` and the
heavy run's overload rerun, with their tests. Axonn picks the fixes up
with its next Lagrange pin and drops its `scope_hook` ledger row.
