## 1. The helper

- [ ] 1.1 Write `coding-loop/FR-10330/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_env_test.exs`; red while a slot command inherits `MIX_BUILD_ROOT`. Then add `Lagrange.Loop.SlotEnv` (now `Spawn`), `Gatehouse.Worktrees.Add.unset/0`, and move every slot `System.cmd` of the runner onto it. Verify S1, S2 and `task_gate_guards_env_test.exs`. {tier: standard}

## 2. One spawn helper

- [ ] 2.1 Write `coding-loop/FR-10390/S1` to `S4` in `packages/lagrange_loop/test/lagrange/loop/spawn_test.exs` and `S5` in `spawn_sentinel_test.exs` first; red while a child inherits the sentinels, outlives its deadline or caller, or a spawn sits outside the helper. Then grow `SlotEnv` into `Lagrange.Loop.Spawn` (scrub list with the git location variables, required deadline, process-group kill, output cap, `open/3`, `stop/2`) and move every `System.cmd`, `Port.open` and `:os.cmd` of `lagrange_loop/lib` onto it, `MainStatic` through `Gatehouse.StaticCheck.run/3`. Verify S1 to S5, `preformat_test.exs`, `warm_lock_test.exs`, `cli_local_bin_test.exs`, `main_static_test.exs`. {tier: standard}
- [ ] 2.2 Write `coding-loop/FR-10390/S6` in `packages/lagrange_loop/test/lagrange/loop/task_gate_guards_env_test.exs` first; red while the guards inherit `GATEHOUSE_ACTOR=runner`. Then run the guards as `GATEHOUSE_ACTOR=agent`. Verify S6 and the file's other tests. {tier: standard}
