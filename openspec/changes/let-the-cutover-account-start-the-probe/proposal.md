## Why

`release.sh` starts `<product>-probe@<slot>.service` through `sudo -n` before it switches slots (`probe_sandbox`), but the cutover account's sudoers file from the `accounts` role grants no probe unit. Axonn kept its own sudoers file at `/etc/sudoers.d/axonn-deploy` with the probe grants, which hid the gap: a product that relies on the framework's file alone gets a refused `sudo`, the probe reads as failed on both slots, and the deploy records `degraded` while the sandboxes are fine.

## What Changes

- `accounts/templates/cutover.sudoers.j2` grants `start <product>-probe@a.service` and `start <product>-probe@b.service`, so Axonn can drop its copy.
- `drift/tasks/units.yml` skips enabling the drift timer and path unit under `--check` when the unit file is absent. A check converge on a host that predates the path unit (`deployment/FR-290`) failed with "Could not find the requested service <product>-drift.path", because the check run reports the template as changed but installs nothing.

## Non-Goals

- Deriving the grant list from `release.sh`.
- Granting the probe only to products that register `lagrange_hosting`. `let-extensions-extend-the-host` (`deployment/FR-277`) renders the line from hosting's manifest and replaces this one. Until then a product without the probe unit holds a grant for a unit it does not have, and `release.sh` skips the probe when the unit is absent.

## Capabilities

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-308`, the cutover account may start each slot's sandbox probe, and `deployment/FR-309`, a check converge enables no drift unit it has not installed.

## Impact

- `packages/lagrange_host/priv/ansible/roles/accounts/templates/cutover.sudoers.j2`.
- `packages/lagrange_host/test/cutover_sudoers_test.exs`.
- `packages/lagrange_host/priv/ansible/roles/drift/tasks/units.yml`.
- `packages/lagrange_host/test/drift_units_check_mode_test.exs`.
