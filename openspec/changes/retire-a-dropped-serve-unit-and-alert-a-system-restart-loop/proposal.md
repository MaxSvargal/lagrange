## Why

On the check host 178 on 2026-12-11, `lagrange-console-serve.service` was
`activating (auto-restart)` with `NRestarts=225334`: every 5 s its
`ExecStart`, `/opt/lagrange-console/current/bin/lagrange_console`, failed with
`status=203/EXEC`, since `/opt/lagrange-console` holds an empty `releases`
and no `current`. The unit file dates from 2026-11-22 and lacks the
`deployment/FR-2626` condition and start limit, though the converge of
2026-12-11T00:35Z ran at e256b5309d, the commit that added them.

The host no longer serves anything (`check-host-178/ops/host.exs`: "No loop,
nothing served"), so `lagrange_serve_rows` is empty and the role skips
`tasks/serve.yml`, which alone writes the units. Nothing retires the unit of a
row that stops serving: `lagrange-serve-sites` (`deployment/FR-400`) prunes
only the Caddy site, and only while some row still serves. The unit stays
enabled with the old text, and the systemd default start limit (5 in 10 s)
never trips at `RestartSec=5`.

The health pass missed it too: the collector lists failed system units and
restarts of loop accounts' user units only (`deployment/FR-1616`,
`coding-loop/FR-1962`); a unit restarting on failure is activating, never
failed.

Evidence (at ab08e8fb0a):

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml:121` includes `serve.yml` only when a row or a static site serves.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve.yml:97` prunes sites, never units.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:53` lists failed system units, and `restarts()` asks only `--user` managers.

## What Changes

- A new script `files/lagrange-serve-units DIR KEEP...`, run by
  `tasks/main.yml` on every converge, retires each role-written
  `NAME-serve.service` whose row no longer serves: `disable --now`,
  `reset-failed`, remove, one `daemon-reload`. A unit without the role's
  header stays and is named. Account, database, release and secrets stay, as
  with a dropped site (`deployment/FR-2628`).
- The collector writes `restarts-system.txt` for the system's `lagrange-*`
  and `*-serve` units, and the pass raises it like a loop account's
  restarts, with the system journal in its act (`deployment/FR-2629`).

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `loop-host`: two ADDED requirements (`deployment/FR-2628`,
  `deployment/FR-2629`).

## Impact

Apps: lagrange_host, lagrange_loop.

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-units` (new),
  `tasks/main.yml`, `files/lagrange-health-units`.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex`.
- On 178 the next `loop_host` converge removes `lagrange-console-serve.service`
  and `resher-serve.service`; `/opt/lagrange-console`, `/var/lib/lagrange-console`
  and the secrets under `/etc/lagrange/serve` stay.
