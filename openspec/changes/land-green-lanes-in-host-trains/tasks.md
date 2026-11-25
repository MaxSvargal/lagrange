## 1. The watch starts the lander

- [x] 1.1 Write `coding-loop/FR-598/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_lander_test.exs`, with a real queue under a tmp repository's common git directory and a `:start` stub that records the units it is asked for; both are red on the base, where the tick starts no lander. Then add the lander start of design D1 to `Lagrange.Loop.Watch` and `land: [auto:]` to `Lagrange.Loop.Config`. Oracle: a start that ignores the lock passes S1's first tick and fails its second; one that ignores `auto` fails S2. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_lander_test.exs` green, S1 and S2 red on the base.
  Verified 2026-11-25 (carried from `land/train-1121L-1122` 5a33f0105 onto main 61469e52a): 3 tests green, `watch_test.exs` green beside them (6); on main S1 failed (no `{:started, "land", ...}`); S2 passed on main, where `land: [intake:]` already loads and no tick starts a lander, so S2 is proved by the second fault below.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- `lander/3` dropped the `lander != nil` test, so a live lander's lock no longer stops a start
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_lander_test.exs:26 -- "coding-loop/FR-598/S1 a queued entry starts one lander" (the second tick started a second lander)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- `lander/3` dropped the `land: [auto: false]` test
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_lander_test.exs:48 -- "coding-loop/FR-598/S2 no lander when the switch is off"
  Decision: an entry whose newest land-log outcome at its queued head is `failed` starts no lander until a new head of its branch is queued, so a returned entry does not restart the lander and re-run its prepush at every tick (test "an entry whose owner lives, or that was returned at its head, starts no lander").

## 2. The intake

- [x] 2.1 After 1.1, write `coding-loop/FR-599/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs`, over a local bare mirror and a lander step runner that passes or fails by branch; red on the base, where no `train/` head is read. Then add the intake of design D2 and `land: [intake:]`. Oracle: an intake that keys the inbox item by change alone opens a second item in S2 after a new head; one that leaves the branch fails S1's last check. {tokens: 90000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_train_intake_test.exs` green, S1 and S2 red on the base.
  Verified 2026-11-25 (carried from `land/train-1121L-1122` 03a45ab8a): 3 tests green, 6 with `watch_lander_test.exs`; after 1.1 and before the intake, S1, S2 and the trailer test failed (no `train/` head queued). S2 asserts step `prepush` under SCR-001, proposed here, not yet decided.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- `returned/3` keyed the inbox item `train:CHANGE` instead of `train:BRANCH:HEAD`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs:93 -- "coding-loop/FR-599/S2 a returned lane opens one item" (no second item after a new head)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- `drop/3` no longer deleted the branch on the mirror
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs:59 -- "coding-loop/FR-599/S1 a pushed lane is queued and landed" (line 77, `train/x` still on the mirror)
  Decision: S2 asserts the step `prepush`, the lander step whose tests fail; the scenario's `test` is no lander step (SCR `scr/001-the-lander-names-no-step-test.md`).
  Decision: the intake pushes a landed merge to the mirror's `main` and `green` in one atomic fast-forward push, since the lander ran `prepush` on that tree; a refused push opens the item as a return at step `push`.

## 3. Green and the forward

- [x] 3.1 Write `coding-loop/FR-600/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs` (a new `describe`, the existing test kept); S2 is red on the base, where `green` moves with any finish gate. Then change `Lagrange.Loop.Runner.land/3` and `Lagrange.Loop.Land.publish/5` by design D3, with the tree check before the push. Oracle: a publish that always sends both refspecs fails S2; one that drops `green` always fails S1. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_land_push_test.exs test/lagrange/loop/land_queue_test.exs` green, S2 red on the base.
  Verified 2026-11-25 (carried from `land/train-1121L-1122` f67ecd463, with the fixture id fix of a9a7cfba9; the push guard of `coding-loop/FR-685` now asks for every pushing mode): 4 tests green, 8 with `land_queue_test.exs` and `land_mirror_push_test.exs`; on the base S2 failed (`green` moved to the merge with `finish_gate: "precommit"`), S1 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- `publish/5` sent the `green` refspec for every pushing mode
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:101 -- "coding-loop/FR-600/S2 a precommit landing leaves green"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- `publish/5` never sent the `green` refspec
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs:90 -- "coding-loop/FR-600/S1 a prepush landing moves both refs" (and both `coding-loop/FR-032/S5` tests)
  Decision: the tree check runs in `Land.land/5` between the merge and `publish/5` for every pushing mode and returns `{:error, :tree, %{merge:, graded:}}`, which the runner parks under key `tree:CHANGE`; no test drives it, since a `--no-ff` merge of a branch rebased on OLD always carries the branch's tree.
- [ ] 3.2 Write `deployment/FR-443/S1` first in `packages/lagrange_host/test/loop_host_mirrors_test.exs` and `S2` in `packages/lagrange_host/test/loop_host_green_proof_test.exs`, with a local bare forward target as `deployment/FR-303/S1` uses; red on the base, where the child `main` is forwarded at once. Then change `templates/post-receive.j2` and `files/lagrange-green` of the `loop_host` role by design D4. Oracle: a hook that compares `main` with `green` before the push holds every `main`; a `lagrange-green` that does not forward fails S2. {tokens: 60000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mirrors_test.exs test/loop_host_green_proof_test.exs` green, S1 and S2 red on the base.

## 4. Figures and gates

- [ ] 4.1 Before 1.1 lands, count from the mirror's `forward.log` and the verdict stream the `main` commits forwarded in the week before with no passed prepush row of their tree, and from the land log the minutes from a branch's first queue entry to its landing; record both under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 4.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-green-lanes-in-host-trains --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
