## 1. The loop unit's mix (`coding-loop/FR-2228`)

- [x] 1.1 `Lagrange.Loop.ServiceUnit.write/3` takes the `mix` of the running Elixir's `bin` (from `:code.lib_dir(:elixir)`), appends that directory to the unit's `PATH` when missing, and fails naming it when `mix` or `elixir` is missing there; the PATH lookup goes. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/service_unit.ex -- take the first `mix` on the given PATH again.
  Caught-by: packages/lagrange_loop/test/service_unit_test.exs -- `coding-loop/FR-2228/S1` (ExecStart is the wrapper) and `S2` (a unit is written).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/service_unit_test.exs`.
- [ ] 1.2 The loop_host role's `tasks/repo.yml` removes the unit's `30-real-mix.conf` when its `ExecStart` mix has `elixir` beside it and restarts the running unit. {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- drop the `elixir` test of the drop-in task.
  Caught-by: packages/lagrange_host/test/loop_host_unit_dropin_test.exs -- `coding-loop/FR-2228/S3` (the wrapper unit loses its drop-in).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_unit_dropin_test.exs --include local_play`.

## 2. A landing waits out the host (`coding-loop/FR-2229`)

- [ ] 2.1 `lagrange-lane-gate`: an attached claim of class land or main with `--wait` refused for the host enters the landing wait, says its place, and ends with exit 75 after `LANE_GATE_LOAD_WAIT_S`. {tokens: 15000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- enter the landing wait for seats only.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs -- `coding-loop/FR-2229/S1` (the landing exits 75 at once) and `S2` (no place line).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_pressure_test.exs --include local_play`.

## 3. Every unit the watch starts runs the watch's mix (`coding-loop/FR-2236`)

- [x] 3.1 `Lagrange.Loop.ServiceUnit.mix/1` returns the running Elixir's `bin/mix` or the error naming its directory; the watch's run, delivery and lander units (`systemd_run`, `lander_unit` in `Lagrange.Loop.Watch`) run it and their reap, never the first `mix` on `PATH`, and start no unit without it. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- make `toolchain_mix/1` return the first `mix` on `PATH` again.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_unit_test.exs -- `coding-loop/FR-2236/S1` (the unit's command is the wrapper) and `S2` (`systemd-run` is called).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_unit_test.exs test/service_unit_test.exs`.
- [x] 3.2 `Lagrange.Loop.Pin.deps_get/2` runs `deps.get` with `ServiceUnit.mix/1`, never the first `mix` on `PATH`, for the watch's pin and lock moves and the run's base move. {tokens: 8000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- run `System.cmd("mix", ["deps.get"], ...)` again.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pin_deps_get_test.exs -- `coding-loop/FR-2236/S3` (the toolchain's `mix` never ran).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/pin_deps_get_test.exs test/lagrange/loop/watch_pin_test.exs test/lagrange/loop/run_fetches_base_test.exs`.

## 4. The environment reader without the test kit (`testing/FR-2073`)

- [x] 4.1 `Lagrange.Env` compiled for `:test` reads `LagrangeTestKit.Env` only when `Code.ensure_loaded?/1` holds at the call, else the OS environment. {tokens: 8000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/env.ex -- make `kit?/0` return `true`.
  Caught-by: packages/lagrange_resource/test/lagrange/env_without_kit_test.exs -- `testing/FR-2073/S1` (the probe node dies with `UndefinedFunctionError`).
  Verify: `cd packages/lagrange_resource && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/env_without_kit_test.exs`.
