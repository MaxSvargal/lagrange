## 1. Refill at the hand-back (`coding-loop/FR-2019`)

- [ ] 1.1 Write `coding-loop/FR-2019/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/refill_at_handback_test.exs` with a fixture watch whose tick is 10 minutes; S1 is red on the base, where `c` starts only at the next tick. Then call the start pass from the loop's end handler in `Lagrange.Loop.Watch`, serialised by the watch's lock (design D1). Oracle: a pass run only on the tick leaves `c` unstarted in S1; a pass that reads the queue's hold as a wait fails S2. {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/refill_at_handback_test.exs` green, S1 red on the base.

## 2. Stack on a handed-back branch (`coding-loop/FR-2020`)

- [ ] 2.1 After 1.1, and after `keep-coding-while-the-train-proves` task 3.1, write `coding-loop/FR-2020/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/stack_on_handback_test.exs`. Then add the start verdict `{:stack, heads}` to `Gatehouse.OpenSpec.DependencyMet` and cut from it in the watch with `stacked_on` on the start event and in the brief (design D2). Oracle: a verdict that requires a queued entry leaves `b` waiting in S1; a verdict that also stacks a branch with no hand-back passes S3's wait. {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stack_on_handback_test.exs` and `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/dependency_met_test.exs` green.

## 3. Forward a stack (`coding-loop/FR-2021`)

- [ ] 3.1 After 2.1, write `coding-loop/FR-2021/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/stack_forward_test.exs` with a fixture repository. Then handle `landed`, a new head and `dropped` of a dependency in `Lagrange.Loop.Runner` (merge, merge, `rebase --onto`) and turn a conflict into a first repair task (design D3). Oracle: a re-cut that merges instead of rebasing keeps `H1` in S3; a conflict left as a held run fails S4's start of other changes. {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stack_forward_test.exs` green.

## 4. A session's own end (`coding-loop/FR-2022`)

- [ ] 4.1 Write `coding-loop/FR-2022/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/session_unit_test.exs`; S1 runs a stub session under a oneshot transient unit of the test user and is tagged for a host with a user manager. Then launch every session in its own transient unit, record `lost` on a stream without a hand-back, resume it once on its id or restart on the branch, and count only own-cause empty hand-backs in the budget (design D4). Oracle: a launch without its own unit leaves no live process in S1; a budget that counts `lost` shows 6 in S2. {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/session_unit_test.exs` green.

## 5. Hand off at the last task (`coding-loop/FR-2030`)

- [ ] 5.1 After 1.1, write `coding-loop/FR-2030/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_hand_off_test.exs` with a fake lander that never answers; both are red on the base, which runs the finish gate in the slot (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:889`) and polls the lander from it (`packages/lagrange_loop/lib/lagrange/loop/land.ex:150`). Then push, enqueue and end at the last task with no setting, and run the finish gate and its rehearsal in the lander (design D5). Oracle: a run that still calls `Land.queued/5` holds the slot past 60 s in S1; a red finish that parks instead of adding a fix task fails S2. {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_hand_off_test.exs` green, S1 red on the base.

## 6. Figures and gates

- [ ] 6.1 Before 1.1 lands, record from the loop host's events the hand-back-to-start p90, the empty hand-backs that name a dependency and the lost sessions that spent a restart over 7 days, `MEASURED <date>`, beside the conveyor's figures in design.md Evidence. Verify: the figures are written here with the command used. {no-behavior: a measurement} {tier: standard}
- [ ] 6.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-development-independent-of-checks --strict`. Verify each exits 0. {no-behavior: gate runs} {tier: standard}
