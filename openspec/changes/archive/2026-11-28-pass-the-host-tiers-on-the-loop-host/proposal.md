## Why

The operator (2026-11-28) moves new work from lanes onto the coding loops
on the CI host loop@217.194.148.240: "We need the loops to run stably on
the CI server." The Lagrange loop checkout there reports a red main
(`~/loops/logs/prepush-104cd987.log`) on two host tiers that pass on the
workstation:

- `tier-topology_container-host` and `tier-integration_docker-host-other`
  run `molecule test -s loop_host`
  (`packages/lagrange_host/test/host_loop_molecule_test.exs:66`,
  `packages/lagrange_host/test/host_loop_topology_test.exs:14`); on 217 the
  converge stops at `Path /home/dev1/.ssh/authorized_keys does not exist`.
- `LagrangeHost.PgUpgradeScenarioTest`
  (`packages/lagrange_host/test/pg_upgrade_scenario_test.exs:157`) asserts
  no pin errors; on 217 the provision fails on `python3-apt must be
  installed to use check mode`, a missing apt key and an undefined
  `getent_passwd`.

A red main on the loop host turns every loop run's prepush red for causes
no task owns.

## What Changes

- The `loop_host` molecule scenario creates every account file its converge
  and verify read, so it converges on a rootless Docker host as on the
  workstation.
- The pg-upgrade scenario's container provides what the provision's check
  mode needs (python3-apt, the apt keys, `getent` facts) before it runs.
- The loop host's daily `lagrange-green-full` run and the loop checkout's
  prepush are green on main.

## Impact

`packages/lagrange_host/priv/ansible/molecule/loop_host/`, the pg-upgrade
scenario fixture under `packages/lagrange_host/test/`, and their tests. No
production host changes.
