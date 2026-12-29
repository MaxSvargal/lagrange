## 1. Pin what the reads answer today

- [x] 1.1 Write `packages/lagrange_host/test/inventory_load_characterization_test.exs` first, over a fixture inventory with `all.vars`, `loop.vars`, a `group_vars/all/a.yml` and a `group_vars/loop/b.yml` that each set one shared name to a different value, and one name set to `false` in `all.vars` and to `"x"` in `group_vars/all`. Assert what `Inventory.value/3`, `loop_var/3`, `resolve/3`, `plays/2` and `loop_rows/2` answer today, including the first-match order and the `false` fall-through, and the error text for a missing inventory file. Green on `main`. Verify the new test and `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_inventory_test.exs test/inventory_defaults_test.exs`. {tokens: 30000}
  Fault-injection plan: reverse the layer list in `inventory_vars/1`; the shared-name case fails.
  Caught-by: `packages/lagrange_host/test/inventory_load_characterization_test.exs`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/inventory.ex -- `inventory_vars/1` returns the layers reversed
  Caught-by: packages/lagrange_host/test/inventory_load_characterization_test.exs -- "all.vars, then loop.vars, then group_vars/all, then group_vars/loop"

## 2. One load per command

- [x] 2.1 Add `%LagrangeHost.Inventory{}`, `Inventory.load/2` and `Inventory.get/2` by the design's target interface. Make `resolve`, `plays`, `allocation` and `loop_rows` take the struct, with the `(config, root, ...)` forms loading once and delegating. `read/1` and `inventory_vars/1` are called only from `load/2`. Verify 1.1 unchanged, plus `host_inventory_test.exs`, `host_plays_test.exs`, `host_allocation_test.exs`, `loop_serve_test.exs` and `loop_connections_test.exs`. {tokens: 40000}
  Fault-injection plan: make `get/2` skip `false` values without falling through; the `false` case of 1.1 fails.
  Caught-by: `packages/lagrange_host/test/inventory_load_characterization_test.exs`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/inventory.ex -- `get/2` answers from the first layer holding the name, a `false` value without falling through
  Caught-by: packages/lagrange_host/test/inventory_load_characterization_test.exs -- "a false value falls through to the next source"
- [x] 2.2 Load the inventory once in `LagrangeHost.LoopProbe.items/4` and in `Mix.Tasks.Host.Converge.converge/3` (at `host.converge.ex:84`, before `LagrangeHost.converge/3` writes), and pass it to `host!`, `loop_rows`, `specs`, `limit`, `allocation`, `fleet_args`, `admin_verified` and `plays`. Replace the five `loop_var/3` calls (`loop_probe.ex:68-76`) and the one at `host.converge.ex:271` with `Inventory.get/2`, and `Inventory.value/3` at `fleet.ex:37` with `Inventory.get(Inventory.load(config, root), ...)`. Delete `loop_var/3` and `value/3`. Verify `host_probe_loop_accounts_test.exs`, `host_probe_loop_units_test.exs`, `host_probe_loop_rows_test.exs`, `host_probe_loop_source_test.exs`, `host_converge_admin_verified_test.exs`, `host_fleet_derive_test.exs`, `host_fleet_converge_test.exs` and `loop_host_fleet_test.exs`. {tokens: 40000}
  Fault-injection plan: load the struct in `converge/3` after `LagrangeHost.converge/3` instead of before; `host_converge_admin_verified_test.exs` fails on its limit.
  Caught-by: `packages/lagrange_host/test/host_converge_admin_verified_test.exs`.
  Oracle: `git grep -n 'loop_var\|Inventory.value' packages/lagrange_host` prints nothing, and `git grep -c 'inventory_vars(' packages/lagrange_host/lib/lagrange_host/inventory.ex` prints 2 (the definition and the call in `load/2`).
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.converge.ex -- the converge passes no `admin_verified` arguments
  Caught-by: packages/lagrange_host/test/host_converge_admin_verified_test.exs -- "a converge as a non-root owner hardens"

## 3. One reader of role defaults

- [x] 3.1 Add `LagrangeHost.RoleDefaults.read/1` and `fetch!/2` by the design. Replace `Inventory.reserved_ports/0`'s and `Inventory.loop_default/1`'s reads, `LoopConnections.default/2` (reading each role's map once per `budget/2`), and `LoopProbe.loop_default/1` and `role_sysctls/0`. Verify `loop_connections_test.exs`, `platform_role_defaults_test.exs`, `host_context_test.exs`, `host_allocation_test.exs` and `host_probe_loop_accounts_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/role_defaults.ex:16 -- `fetch!/2` answers nil for a missing name
  Caught-by: packages/lagrange_host/test/platform_role_defaults_test.exs:32 -- "a default the role does not set raises, naming it"
  Oracle: `git grep -n 'defaults/main.yml' packages/lagrange_host/lib` names only `role_defaults.ex` and `molecule/image.ex`. The wildcard in `molecule/image.ex` reads every role's package list, which is a different job.
- [x] 3.2 Replace the literal copies at `loop_probe.ex:28` and `:71` and `fleet.ex:12` with `RoleDefaults.fetch!("loop_host", "lagrange_loop_source_file")` and `RoleDefaults.fetch!("loop_host", "lagrange_loop_mirror_root")`. The `5432` at `loop_probe.ex:70` stays: no role defaults `lagrange_loop_db_port`, and the roles spell the same fallback as `default(5432)`, for example `roles/loop_host/defaults/main.yml:231`. Verify `host_probe_loop_accounts_test.exs`, `host_probe_loop_source_test.exs` and `host_fleet_add_test.exs`. {tokens: 20000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_probe.ex -- the misspelt key `lagrange_loop_mirror_roots` fetched from the role defaults
  Caught-by: packages/lagrange_host/test/host_probe_loop_accounts_test.exs -- "deployment/FR-251/S4 a low watch limit and a bwrap that cannot create a namespace fail with the numbers"

## 4. Gates

- [x] 4.1 Run `mix gatehouse.step source_rules`, `mix gatehouse.api` and `mix gatehouse.openspec.task_commit read-a-host-inventory-once-per-command --ticked` (Bash timeout 600000). Verify each exits 0 and `packages/lagrange_host/api.snapshot` is unchanged. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
