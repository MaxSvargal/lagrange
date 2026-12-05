## 1. Map keys at the converge (target: 0 converges that fail inside Ansible on a map key)

- [x] 1.1 Test first: `deployment/FR-1613/S1` and `S2` in `packages/lagrange_host/test/host_converge_map_keys_test.exs`, with a scratch host repository, a scratch roles tree holding a map default and a runner stub that records whether `ansible-playbook` ran. S1 is red on the base, which runs Ansible. Then add `LagrangeHost.MapKeys` and its step in the converge's `with` chain (design D1). Verify: `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/host_converge_map_keys_test.exs --max-cases 2` green. Oracle: a check that compares only top-level names passes S1 and fails.
  Fault-injection: `packages/lagrange_host/lib/lagrange_host/map_keys.ex` -- skip the missing-key half of the comparison; S1 no longer names `heavy` as missing.
  Caught-by: `packages/lagrange_host/test/host_converge_map_keys_test.exs` (`deployment/FR-1613/S1`).
  Decisions (lane): the test reads the kernel roles, whose `loop_host` default of `lagrange_loop_lane_gate_max_seconds` has `precommit` and `heavy`, rather than a scratch roles tree (the converge's allocation reads the same `dirs`); a default whose values are all maps (`lagrange_accounts`, `lagrange_default_slot_table`) is a table of named rows and is not checked, as the proposal leaves list rows out; every `group_vars` file counts for the targeted host. Verify not run in the lane (operator mode).

## 2. Old names for one release (target: 0 renames without a row)

- [x] 2.1 Test first: `deployment/FR-1614/S1` and `S2` in `packages/lagrange_host/test/old_names_table_test.exs` (a render of the `loop_host` role and a scratch defaults diff). Then move the `axonn_` mapping into `packages/lagrange_host/priv/ansible/roles/base/vars/old_names.yml`, read the table in `packages/lagrange_host/priv/ansible/roles/base/tasks/old_names.yml`, and add the rename check to `role_render` (design D2). Verify: the file green with the command of 1.1. Oracle: on the base S1 renders an empty `LANE_GATE_MAX_S_HEAVY`.
  Fault-injection: `packages/lagrange_host/priv/ansible/roles/base/tasks/old_names.yml` -- ignore rows with a dotted key; S1 renders an empty value.
  Caught-by: `packages/lagrange_host/test/old_names_table_test.exs` (`deployment/FR-1614/S1`).
  Fault-injection: `packages/lagrange_host/lib/lagrange_host/role_renames.ex` -- compare top-level names only; S2 passes a dropped key.
  Caught-by: `packages/lagrange_host/test/old_names_table_test.exs` (`deployment/FR-1614/S2`).
  Decisions (lane): the `axonn_` prefix stays in `tasks/old_names.yml`, which `ops/baselines/old_names.tsv` already admits, rather than becoming a table row (a row in the vars file would need a new baseline row, a guard file no task names); the table is `lagrange_old_name_rows` in `roles/base/vars/old_names.yml`, loaded by the tasks when run inside the role; the rename check is `LagrangeHost.RoleRenames`, run first by `mix host.scenarios render` against `GATEHOUSE_BASE` or `main`. Verify not run in the lane (operator mode).

## 3. Gates

- [x] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate check-a-renamed-role-variable-against-every-host-inventory --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs}
