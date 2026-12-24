## 1. Copy flags

- [ ] 1.1 Write `coding-loop/FR-2126/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/task_gate_reflink_test.exs` with a fake `cp` on `PATH`, then give `Gatehouse` one OS-keyed flag list and call it from `TaskGate.clone/2`, `CommitGate.clone_build/2` and `Tests.Repeat`. Verify line: both scenarios pass beside `task_gate_snapshot_mtime_test.exs`. {after: none} {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_gate.ex -- put `-c -p -R` first on Linux again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_gate_reflink_test.exs -- Linux asks for a reflink first
- [ ] 1.2 Replace the `cp -a` lines of `files/lagrange-trainq` with the same OS choice (`--reflink=auto -a`). Verify line: the trainq render test in `packages/lagrange_host/test` still passes. {no-behavior: flag choice; the host's coreutils decides} {after: 1.1} {tokens: 20000} {tier: standard}

## 2. Volume

- [ ] 2.1 Write `deployment/FR-2212/S1`, `S2` and `deployment/FR-2048/S1` in `packages/lagrange_host/test/loop_host_loop_volume_test.exs`, then extend `lagrange-loop-volume` with a second root, include `lagrange_loop_lane_gate_dir` in `loop_volume.yml` and raise the health alert for each `left:` line. Verify line: the three scenarios pass beside the existing ones in that file. {after: none} {tokens: 100000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-loop-volume -- skip the in-use check for the second root
  Caught-by: packages/lagrange_host/test/loop_host_loop_volume_test.exs -- a running seat stays
- [ ] 2.2 After the pin bump, converge loop host 217 with `lagrange_loop_volume: true` until no `left:` remains, and re-measure `df -T` of `~/lane-gate` and the `.gate-*` copy time. Verify line: a person's step, recorded in the change. {no-behavior: host converge; person step} {after: 2.1} {tokens: 10000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate put-the-lane-gate-trees-on-the-reflink-volume --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000} {tier: standard}
