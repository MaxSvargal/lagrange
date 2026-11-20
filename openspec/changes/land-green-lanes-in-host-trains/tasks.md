## 1. The watch starts the lander

- [ ] 1.1 Write `coding-loop/FR-598/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_lander_test.exs`, with a real queue under a tmp repository's common git directory and a `:start` stub that records the units it is asked for; both are red on the base, where the tick starts no lander. Then add the lander start of design D1 to `Lagrange.Loop.Watch` and `land: [auto:]` to `Lagrange.Loop.Config`. Oracle: a start that ignores the lock passes S1's first tick and fails its second; one that ignores `auto` fails S2. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_lander_test.exs` green, S1 and S2 red on the base.

## 2. The intake

- [ ] 2.1 After 1.1, write `coding-loop/FR-599/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs`, over a local bare mirror and a lander step runner that passes or fails by branch; red on the base, where no `train/` head is read. Then add the intake of design D2 and `land: [intake:]`. Oracle: an intake that keys the inbox item by change alone opens a second item in S2 after a new head; one that leaves the branch fails S1's last check. {tokens: 90000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_train_intake_test.exs` green, S1 and S2 red on the base.

## 3. Green and the forward

- [ ] 3.1 Write `coding-loop/FR-600/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_land_push_test.exs` (a new `describe`, the existing test kept); S2 is red on the base, where `green` moves with any finish gate. Then change `Lagrange.Loop.Runner.land/3` and `Lagrange.Loop.Land.publish/5` by design D3, with the tree check before the push. Oracle: a publish that always sends both refspecs fails S2; one that drops `green` always fails S1. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_land_push_test.exs test/lagrange/loop/land_queue_test.exs` green, S2 red on the base.
- [ ] 3.2 Write `deployment/FR-443/S1` first in `packages/lagrange_host/test/loop_host_mirrors_test.exs` and `S2` in `packages/lagrange_host/test/loop_host_green_proof_test.exs`, with a local bare forward target as `deployment/FR-303/S1` uses; red on the base, where the child `main` is forwarded at once. Then change `templates/post-receive.j2` and `files/lagrange-green` of the `loop_host` role by design D4. Oracle: a hook that compares `main` with `green` before the push holds every `main`; a `lagrange-green` that does not forward fails S2. {tokens: 60000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mirrors_test.exs test/loop_host_green_proof_test.exs` green, S1 and S2 red on the base.

## 4. Figures and gates

- [ ] 4.1 Before 1.1 lands, count from the mirror's `forward.log` and the verdict stream the `main` commits forwarded in the week before with no passed prepush row of their tree, and from the land log the minutes from a branch's first queue entry to its landing; record both under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 4.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-green-lanes-in-host-trains --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
