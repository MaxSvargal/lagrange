## 1. Loop runner

- [ ] 1.1 Write `coding-loop/FR-2145/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_once_test.exs` (red on the base), then make the runner's task commit run the guards only and take the Verify tests as the task check. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_once_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:4149 -- a task commit that still runs `gatehouse.run precommit` fails S1.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_once_test.exs:1 -- "a task commit starts no full gate".
- [ ] 1.2 Write `coding-loop/FR-2146/S1`, `S2` and `coding-loop/FR-2147/S1` first in the same file (red on the base), then run one full precommit on the head at the end of a run or batch through the finish gate, one fix turn for all findings, no hand-off on red. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_once_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:948 -- an end gate that runs once per task, or one fix turn per step, fails S1 or S2.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_once_test.exs:1 -- "one gate at the end".

## 2. Plugin hooks

- [ ] 2.1 Write `testing/FR-2063/S1` to `S4` first in `packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs` (red on the base), then add `on_lane/1` to `gate-lib.sh` and use it in `precommit.sh` and `background-gate.sh`. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin/lane_commit_test.exs test/claude_plugin/background_gate_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/background-gate.sh:44 -- a queue that ignores the lane leaves a want file after a lane commit.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs:1 -- "a lane commit starts no gate".

## 3. Git hook

- [ ] 3.1 Write `testing/FR-2064/S1` to `S3` first in `packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs` (red on the base), then make the `pre-commit` hook run only `readonly` and `test_integrity` for `GATEHOUSE_ACTOR=agent` or `runner` on a lane. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin/lane_commit_test.exs` green.
  Fault-injection: packages/gatehouse/priv/githooks/pre-commit:1 -- a hook that runs the full gate for an agent on a lane calls `gatehouse.run`.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_commit_test.exs:1 -- "a subagent's lane commit runs two guards".

## 4. Protocol

- [ ] 4.1 Write `testing/FR-2065/S1` first in `packages/gatehouse_openspec/test/claude_plugin/lane_protocol_test.exs` (red on the base), then reword the Gates section of the lane protocol skill. {tokens: 15000}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin/lane_protocol_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:1 -- a skill that still asks for a gate after each task fails S1.
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_protocol_test.exs:1 -- "the protocol names the one gate".
