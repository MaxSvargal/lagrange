## Why

On 2026-11-09 a test play of the loop_host playbook overwrote the
prepush account's `lagrange-green.path` unit with tmp paths. The
unit no longer watched its mirror's `lagrange-green-request`, so
pushes to `main` wrote a request and no proof started, silently,
until a person noticed. Two gaps let it happen:

- Nothing reports that `lagrange-green.path` watches the wrong file.
  `mix lagrange.loop status` and the host probe show a healthy host.
- A role test can write where the real host reads. At least one role
  default under `/etc` or a real home was not overridden into the
  test's tmp dir (`lagrange_loop_pool_sudoers`), and the server broke.

## What Changes

- **The probe checks the proof unit.** `0ee6d3041` (2026-11-11)
  retired `lagrange-green.path`: `main` is now proved by each
  account's nightly `lagrange-green-full.timer`, which starts
  `lagrange-green-full.service` on the mirror. The loop host probe
  (`LagrangeHost.LoopProbe`, shown by `mix host.probe --loop` and at
  the end of `mix host.converge`)
  adds a row per prepush mirror: `ok` when the user unit
  `lagrange-green-full.service` has `ExecStart` on that mirror and
  `lagrange-green-full.timer` is linked under `timers.target.wants`,
  `fail` naming the mirror the service names and the expected one
  when it does not, or when either unit is absent.
- **Role tests are off the real host.** Audit every default of the
  `lagrange_host` roles that points under `/etc`, `/usr/local`,
  `/srv` or a real home, and make each test that runs a play, a role
  or a template override it into its `tmp_dir`. A guard test fails
  when a test reaches a default path outside its tmp dir.

## Non-Goals

- Repairing the unit from the probe; the probe reports only.
- Changing how the converge installs the units.
- Running any play against the real host.

## Impact

- `packages/lagrange_host/lib/lagrange_host/loop_probe.ex` and the
  loop status rendering in `lagrange_loop`.
- `packages/lagrange_host/test` (role and play tests) and
  `packages/lagrange_host/lib/lagrange_host/playbook.ex` defaults.
- The `coding-loop` and `deployment` specs gain the probe row when
  this change is approved: a spec delta joins this change then.

## Related

`deployment/FR-262` installs the unit and is archived work; this
change adds no behaviour to it.

## Consumers

- `packages/lagrange_host/lib/lagrange_host/loop_probe.ex`: `mix
  lagrange.loop status` on the loop host reads the new row, so a
  path unit on the wrong file shows before a push goes unproven.
  Cost: one `systemctl --user show` call per prepush mirror.
- RESHER: its loop host converge runs the same probe through its
  pin of this package.
  Cost: as above.
  Escape hatch: none needed; a host with no prepush mirror gets no
  row.
