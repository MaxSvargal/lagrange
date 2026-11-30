## Why

The rootless docker of the `gate` account on the check host (178) puts every test container (`resher-pg-test`,
`lagrange-test-pg`, garage, s3) in `user.slice` of the account's user manager, at the default `CPUWeight=100`.
Beside it sit `heavy.slice` at `CPUWeight=1000` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/heavy.slice.j2:6`,
where the prepush runs go) and `lagrange.slice` at 100 (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/app.slice-10-lagrange.conf.j2:3`).
Under load a train prepush gets about 70% of the CPU and its own test database about 7%, so a BEGIN waits in
Postgrex recv until the 180 s timeout. RESHER trains rstrain41 and rstrain42 went red that way on property tests,
a different test each train, with no RESHER landing from 06:00Z to 19:00Z on 2026-11-27.

A stopgap was applied by hand (`systemctl --user set-property user.slice CPUWeight=2000` as `gate`). A hand
setting is not in the role, so a rebuilt host loses it.

## What Changes

- The `loop_host` role writes the drop-in `user.slice.d/10-lagrange.conf` in the account's user unit directory
  with `CPUWeight` from the inventory key `lagrange_loop_container_cpu_weight` (default 2000, above
  `heavy.slice`), on every account of a host that has lane-gate rows, and reloads the user manager when it changes.
- A host with no lane-gate rows gets no such file; an empty key turns the setting off.

## Non-Goals

- Moving the containers into their own slice, or changing the weights of `heavy.slice` and `app.slice`.
- Weighing IO of the containers.

## Capabilities

### New Capabilities

### Modified Capabilities
- `deployment`: `FR-1596`, a new requirement on the CPU weight of the test containers' slice.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml`, `defaults/main.yml`, a new template
  `templates/user.slice-10-lagrange.conf.j2`.
- `packages/lagrange_host/test/loop_host_prepush_test.exs`.
- No new dependency.
