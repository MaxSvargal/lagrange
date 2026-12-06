## Why

The owner, 2026-12-06 (translated): "all of the orchestrator's routine goes into the platform or into the steward". The steward only helps where it runs, and today it runs where a host's inventory says so: the `loop_host` role writes the steward's units only under `lagrange_steward_enabled: true` and its policy only when the inventory sets `lagrange_steward_policy` (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:343`, `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:79`). The health pass follows the same switch (`lagrange_health_enabled: "{{ lagrange_steward_enabled }}"`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:390`). When the loops move to another host, the steward and its alerts stay behind.

## Evidence

- Measured by the orchestrator on 2026-12-06: the loops moved from loop host 130 to 178. For hours the steward on 130 kept passing over 130's stale loop database, and 178 had no steward ("policy: cannot read: no such file or directory"). Nothing alerted: 130's steward did not fail, and 178 had neither a steward nor a health pass.
- The steward policy lived only in 130's host inventory, so a converge of 178 could not have written it.

## What Changes

- **The fleet's loop role brings the steward (`deployment/FR-2202`).** The fleet file (`deployment/FR-478`) gains one `steward:` key, the policy text for every loop host, with per-repository entries as today. A host whose fleet row has the role `:loop` is converged with the steward's account, checkout, units, timer and health pass, and its policy is written from the fleet's `steward:`; a host with no `:loop` role gets the steward's units stopped and removed. `lagrange_steward_enabled` and the inventory's `lagrange_steward_policy` are removed: a fleet host's converge refuses an inventory that still sets either, naming the fleet key that replaced it. A fleet `:loop` host with no `steward:` key fails its converge naming the key.
- **A steward over a database no loop runs against says so (`coding-loop/FR-2060`).** Before it decides anything for a repository, a steward pass reads that repository's last watch tick on this host from the loop database. When no watch of the repository ticked on this host within three watch periods, the pass decides nothing for it and opens one alert item keyed `alert:steward:no_loop:REPO` through the health pass's alert path (`coding-loop/FR-1617`), closed when a watch ticks again.

## Non-Goals

- Moving loops between hosts; the fleet row says where they run.
- A steward on a check-only host.
- Changing the policy's language or its rules.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2202`.
- `coding-loop`: adds `coding-loop/FR-2060`.

## Metric

- Loop hosts with loops and no steward: 1 of 2 on 2026-12-06 (178). Target 0 at every converge.
- Hours a steward passed over a database no watch ticked against: several on 2026-12-06, unalerted. Target: an alert item within 3 watch periods.

## Impact

- `lagrange_host`: `LagrangeHost.Fleet` (the `steward:` key and the derived `lagrange_steward_policy_text`), the `loop_host` role's steward and health tasks and defaults.
- `lagrange_loop`: `Lagrange.Loop.Steward` (the tick read before a repository's pass), the alert of `Lagrange.Loop.HealthPass`.
- Host repositories: the steward policy moves from a host inventory into the fleet file once.
