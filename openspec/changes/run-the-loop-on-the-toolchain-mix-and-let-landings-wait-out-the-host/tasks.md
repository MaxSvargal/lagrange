## 1. The loop unit's mix (`coding-loop/FR-2228`)

- [ ] 1.1 `Lagrange.Loop.ServiceUnit.write/3` takes the `mix` of the running Elixir's `bin` (from `:code.lib_dir(:elixir)`), appends that directory to the unit's `PATH` when missing, and fails naming it when `mix` or `elixir` is missing there; the PATH lookup goes. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/service_unit.ex -- take the first `mix` on the given PATH again.
  Caught-by: packages/lagrange_loop/test/service_unit_test.exs -- `coding-loop/FR-2228/S1` (ExecStart is the wrapper) and `S2` (a unit is written).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/service_unit_test.exs`.
- [ ] 1.2 The loop_host role's `tasks/repo.yml` removes the unit's `30-real-mix.conf` when its `ExecStart` mix has `elixir` beside it and restarts the running unit. {tokens: 10000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- drop the `elixir` test of the drop-in task.
  Caught-by: packages/lagrange_host/test/loop_host_unit_dropin_test.exs -- `coding-loop/FR-2228/S3` (the wrapper unit loses its drop-in).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_unit_dropin_test.exs --include local_play`.

## 2. A landing waits out the host (`coding-loop/FR-2229`)

- [ ] 2.1 `lagrange-lane-gate`: an attached claim of class land or main with `--wait` refused for the host enters the landing wait, says its place, and ends with exit 75 after `LANE_GATE_LOAD_WAIT_S`. {tokens: 15000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- enter the landing wait for seats only.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs -- `coding-loop/FR-2229/S1` (the landing exits 75 at once) and `S2` (no place line).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_pressure_test.exs --include local_play`.
