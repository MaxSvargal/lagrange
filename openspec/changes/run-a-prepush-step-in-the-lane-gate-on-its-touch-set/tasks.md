## 1. Lane steps

- [ ] 1.1 Write first `packages/gatehouse/test/gatehouse/lane_steps_test.exs` for `gates/FR-089/S1`, `S2` and `S3` over a fixture product tree with a `prepush` alias and `lane_steps:`; red on the base (no task). Then add the `lane_steps` key to `Gatehouse.Config`, the module `Gatehouse.LaneSteps` (entry check against the prepush, touch match from the merge base, run with the prepush command) and the task `mix gatehouse.lane.steps`. Verify `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/lane_steps_test.exs` passes. Oracle: S2 fails when the touch set is read from HEAD's last commit instead of the merge base, and S3 fails when the entry is matched by its first word. {tokens: 40000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- the entry check compares only the task name, so `fixture.check --quick` is accepted
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_test.exs -- "a step outside the prepush is refused"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- an untouched entry runs anyway
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_test.exs -- "an untouched step is unaffected"

- [ ] 1.2 Write first `packages/lagrange_host/test/loop_host_lane_gate_lane_steps_test.exs` for `gates/FR-089/S4` (fixture seat whose `mix precommit` passes and whose `mix gatehouse.lane.steps` fails); red on the base. Then make the `precommit` branch of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` run `mix gatehouse.lane.steps` after `mix precommit`, skipping it with a printed note when the seat's pinned gatehouse has no such task. Verify the script test passes and `shellcheck` is green. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the lane steps run but their exit is ignored
  Caught-by plan: packages/lagrange_host/test/loop_host_lane_gate_lane_steps_test.exs -- "the lane gate runs the lane steps after precommit, the hook does not"

- [ ] 1.3 Write first `packages/gatehouse/test/gatehouse/lane_steps_cheap_test.exs` for `gates/FR-094/S1`, `S2` and `S3` over a fixture product with a `cheap:` list, a base and a lane branch; red on the base, whose lane steps read no `cheap:` key. Then make `Gatehouse.LaneSteps` run the `cheap:` entries on a throwaway merge with the base through the lander's reader of `coding-loop/FR-455`, before the `lane_steps:` entries (design D5). Verify `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/lane_steps_cheap_test.exs test/gatehouse/lane_steps_test.exs` passes. Oracle: S1 fails when the entries run on HEAD instead of the merge. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- run the `cheap:` entries on HEAD, not on the merge with the base
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_cheap_test.exs -- "a cheap entry red on the merge fails the lane gate"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- a hard-coded copy of the default list in place of the `cheap:` read
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_cheap_test.exs -- "a step added to the cheap list runs in the lane gate with no other edit"

## 2. Measurement

- [ ] 2.1 Write first `packages/gatehouse/test/gatehouse/lane_steps_report_test.exs` for `gates/FR-090/S1`, `S2` and `S3`; red on the base. Then append `prepush_only_red` where the prepush verdict is recorded and add `--report [--days N]` to `mix gatehouse.lane.steps`. Verify the test passes. Oracle: S2 fails when any red step outside precommit is enough to record the event. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- a red with a precommit step among its red steps is recorded
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_report_test.exs -- "a red that precommit also judges is not recorded"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/lane_steps.ex -- `queued_s` counted from the prepush start instead of `GATEHOUSE_QUEUED_AT`
  Caught-by plan: packages/gatehouse/test/gatehouse/lane_steps_report_test.exs -- "a red on a prepush-only step is recorded"

- [ ] 2.2 Document `lane_steps:` in `packages/gatehouse/usage-rules.md` and add `lane_steps: []` to the generated template's `.gatehouse.exs`. Verify `mix openspec.check` and the generated app gates test pass. {after: 2.1} {no-behavior: docs and an empty setting} {tokens: 10000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate run-a-prepush-step-in-the-lane-gate-on-its-touch-set --strict`. Verify each exits 0. {after: 2.2} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 Two weeks after the lane gate runs the `cheap:` list on the check host, record per week the `prepush_only_red` events by step, the train `RED`, `BISECT` and `HELD-RED` lines, and the lane gate seconds the `cheap:` entries took (sobelow among them when listed), in design.md `## Evidence` as MEASURED against 55 lines in two days. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
