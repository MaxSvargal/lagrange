## 1. The remote proof

- [x] 1.1 Write `coding-loop/FR-682/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_remote_proof_test.exs`, over the fixture repository of `land_queue_test.exs` with `.gatehouse.exs` setting `land: [proof: :remote]` and a `:land_proof` override whose seats and start answer by script and whose pause records instead of sleeping; red on the base, where the step takes a local seat. Then add `:land` to `Gatehouse.Config`'s keys, the seat loop of design D1 to `Gatehouse.OpenSpec.Land.Steps`, and the `waiting` outcome and exit 75 of design D2 to `Gatehouse.OpenSpec.Land` and `Lagrange.Loop.Land`. Oracle: a proof that returns a refusal as red fails S1 and S2; one that retries a red exit fails S3. {tokens: 80000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_remote_proof_test.exs test/gatehouse/open_spec/land_queue_test.exs` green (8 tests, 0 failures).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex -- a refused seat returned `{:error, reason}` instead of asking the next seat
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_remote_proof_test.exs -- "a busy seat passes the proof to the next seat, which lands the lane"
  Result: the same edit also failed "every seat busy for every round leaves the entry waiting and the run exits 75". Adding exit 1 to `@unproven` failed "a proof that ran red fails the lane at prepush and is not tried again" alone.
- [x] 1.2 After SCR-001: write `coding-loop/FR-682/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_remote_proof_test.exs`, with a hand-back seat `dev1` in the fixture's `.gatehouse.exs`, a host seats file through the `:env` override `GATEHOUSE_HEAVY_SEATS` and a `:land_proof` override that scripts only `start:`; red on the base, where `dev1` is asked first. Then add `Gatehouse.HeavyRun.Remote.seats/2` with `host_first: true` and take it in `Land.Steps`. Oracle: the host seats appended after the others, as `seats/1` does, fails S5. {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_remote_proof_test.exs` green, and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_host_seats_test.exs` green. (5 tests and 3 tests, 0 failures; S5 red on the base with no start on `check`.)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- with `host_first: true` the host seats appended after the others (`rest ++ first`)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_remote_proof_test.exs -- "the host file's seats are asked first"
  Result: with the fault `dev1` ran the prepush and `check` was never started; S1 to S4 and `testing/FR-1437/S1` stayed green.

## 2. The lead time

- [x] 2.1 Write `coding-loop/FR-683/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_lead_time_test.exs`, with the queue entry's `queued` and a fixture log written directly; red on the base, where a landed outcome has no `lead_s`. Then add design D3 to `Gatehouse.OpenSpec.Land`. Oracle: a lead taken from the newest head's time fails S1; a median over failed outcomes too fails S2. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/land_lead_time_test.exs` green (2 tests, 0 failures; with the land tests 10).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/store.ex -- `put/2` took the new head's `queued` instead of keeping the first
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_lead_time_test.exs -- "the lead time runs from the first queue entry, not the newest head"
  Result: a p90 at rank `ceil(0.5 * N)` failed "status prints the median and p90 lead over the landed outcomes" alone.

## 3. The after-landing commands

- [x] 3.1 Write `coding-loop/FR-684/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/after_landing_test.exs`, over a tmp repository and commands that append to a file; red on the base, where no module runs them. Then add `Lagrange.Loop.AfterLanding` of design D4, `after_landing:` to `Lagrange.Loop.Config` and its call in `Lagrange.Loop.Watch.tick/2`. Oracle: a run keyed by tick instead of head fails S1's second tick; one that stops at a failure fails S2. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/after_landing_test.exs` green (3 tests, 0 failures; with `watch_test.exs` 6).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/after_landing.ex -- the head was never recorded, so every tick ran the commands again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/after_landing_test.exs -- "each command runs once per base head, in order"
  Result: stopping the run at the first failing command failed "a failing command opens one item and the next command still runs" alone. The test calls `AfterLanding.run/3` directly; the call in `Watch.tick/2` is covered only by `watch_test.exs` staying green.

- [x] 3.2 After SCR-002: write `coding-loop/FR-684/S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_after_landing_test.exs`, over `Watch.tick/2` with a stub `systemd-run`; red on the base, where no unit is started. Then start the commands through the unit helper the staging deploy uses, with the hidden command `mix lagrange.loop after_landing`. {after: 3.1} {tokens: 40000} {subject: Run the after-landing commands in a unit of their own}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_after_landing_test.exs test/lagrange/loop/after_landing_test.exs` green (5 tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `AfterLanding.start/4` got no detach, so the watch's own process ran the commands
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_after_landing_test.exs -- "a slow command runs in its own unit, the tick starts a change, the newest head runs once"
  Result: red as well with the check of the running unit dropped (a second unit started) and with the recorded head ignored (a unit at a head already run).

- [x] 3.3 Write the test of SCR-003 (`deployment/FR-12262/S1`, proposed; tagged `coding-loop/FR-684` until it is accepted) first in `packages/lagrange_host/test/loop_host_mix_local_test.exs`, red on the base, where `gatehouse.seat.install`, an after-landing command, waits for a seat; then add it to the commands `lagrange-mix` runs in place. {after: 3.2} {tokens: 10000} {tier: standard} {subject: Move the seat registration into an approved change}
  Built: 143eb08ce5.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the `gatehouse.seat.install` line of `in_place` dropped
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "the seat registration runs on this host's build, never on a seat"
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_local_test.exs` green (15 tests).

## 4. The push guard

- [x] 4.1 Write `coding-loop/FR-685/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/land_mirror_push_test.exs`, with a local bare `origin` and, for S2, `remote.origin.pushurl` set to `ssh://git@example.invalid/x.git`; S2 red on the base, where the push is tried. Then add the check of design D5 to `Lagrange.Loop.Land`. Oracle: a check of the fetch URL alone passes the pushurl of S2 and fails it. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/land_mirror_push_test.exs` green (3 tests, 0 failures; with `runner_land_push_test.exs`, `land_queue_test.exs`, `staging_test.exs` and `topology_test.exs` also green). The runner's own push after a landing to another base asks the same check, and a `{:error, :push, detail}` landing parks the change.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex -- `mirror/1` read `git remote get-url origin`, the fetch URL, instead of the push URL
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_mirror_push_test.exs -- "an origin whose push URL is not on this machine is refused before any push"
  Result: with the fault the landing tried the push to `ssh://git@example.invalid/x.git` and returned `:conflict`; the other two tests stayed green.
- [x] 4.2 Once `Lagrange.Loop.Train` of `land-green-lanes-in-host-trains` is on the base, add a case to `packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs` where the train's `origin` push URL is not a path and the landed entry is returned at step `push` with nothing pushed; then make the train's push call the check of task 4.1. Verify that file green. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_train_intake_test.exs` green (4 tests; 10 with `land_mirror_push_test.exs` and `watch_lander_test.exs`). `Lagrange.Loop.Train` came onto this lane with `land-green-lanes-in-host-trains` 1.1 and 2.1 (lane/landfix-1125). The new case was red first: the train tried the push and returned at `push` with ssh's "Could not resolve hostname", not the URL. The branch delete after a return asks the same check, so a refused origin sees no push at all.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- `landed/3` pushed without `Land.mirror/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_train_intake_test.exs:83 -- "a landed entry whose origin push URL is not a path is returned at push, nothing pushed"

## 5. Settings, figures and gates

- [ ] 5.1 Person step: in Lagrange's `.gatehouse.exs` set `land: [proof: :remote]` and `loop: [after_landing: [["mix", "gatehouse.seat.install"]]]`, and run `mix gatehouse.config.check` (or `mix precommit`'s config step). Verify the settings load on the loop host with `lagrange-loop lagrange status`. {tokens: 5000} {no-behavior: settings of a protected file} {tier: standard}
- [ ] 5.2 After 20 landings through the chain, record the `lead:` line of `mix gatehouse.land status` on the loop host and the count of trains a person built that week under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 10000} {no-behavior: a measurement} {tier: standard}
- [ ] 5.3 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-a-green-lane-without-the-orchestrator --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
