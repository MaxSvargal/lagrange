## 1. Behaviour

- [ ] 1.1 Write `coding-loop/FR-10237/S1`, `S2` in `packages/lagrange_loop/test/clone_every_tree_copy_and_show_a_full_copy_test.exs`, then add `Gatehouse.Clone.copy/3` and call it from the five copy sites. {tier: standard}
  Verify: the file's tests pass on a lane-gate seat.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_gate.ex -- the old list with `-c -p -R` first
  Caught-by: packages/lagrange_loop/test/clone_every_tree_copy_and_show_a_full_copy_test.exs -- a task gate's snapshot asks cp for a clone before any plain copy
- [ ] 1.2 Write `coding-loop/FR-10238/S1`, `S2` in the same file, then add `Gatehouse.Clone.full_copy/2` and the `copies` check of `Preflight.machine/2` and `doctor`. {tier: deep}
  Verify: the file's tests pass on a lane-gate seat.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- no `copies` check
  Caught-by: packages/lagrange_loop/test/clone_every_tree_copy_and_show_a_full_copy_test.exs -- the doctor warns that copies under the loop root are full copies
- [ ] 1.3 Write `deployment/FR-9354/S1`, `S2` in `packages/lagrange_host/test/loop_host_loop_volume_test.exs`, then add the `probe` phase and `lagrange_loop_volume: auto`. {tier: standard}
  Verify: `mix test test/loop_host_loop_volume_test.exs` in lagrange_host, 12 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- `lagrange_loop_volume: false`
  Caught-by: packages/lagrange_host/test/loop_host_loop_volume_test.exs -- auto, the default, gives the volume to a loop host whose probe found full copies

## 2. Host

- [ ] 2.1 Converge 178 with `mix host.converge --check --host 178 --tags loop_volume`, then without `--check`, with `lagrange_loop_volume_gb` set so the ext4 root keeps 60 G free; re-measure the lane.new copy as a MEASURED row. {no-behavior: host converge; a root step} {later: docs/agents/later.md needs root on 178 and its inventory} {tier: mechanical}
