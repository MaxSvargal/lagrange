## 1. The quiet lane (`testing/FR-1582`)

- [ ] 1.1 Write `testing/FR-1582/S1` to `S4` first in `packages/gatehouse/test/gatehouse/heavy_run/lane_hang_test.exs` with `lane_quiet_minutes` set to a few seconds and fake lane commands; S1 is red on the base (the quiet lane runs on). Then add the quiet-and-idle watch to the seat-side lane runner, the stack dump, the `lane_hung` line and verdict fault, and the settings row. Fault-injection plan: stop the lane without dumping (caught by S1); stop a silent lane on a busy seat (caught by S2); stop a lane that prints (caught by S3); leave the group's grandchild alive (caught by S1). {tokens: 45000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/heavy_run/lane_hang_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stop-a-quiet-test-lane-on-an-idle-seat-and-dump-its-stacks --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
