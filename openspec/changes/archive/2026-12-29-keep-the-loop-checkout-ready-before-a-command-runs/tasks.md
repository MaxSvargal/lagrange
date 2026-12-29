## 1. Tell which lock the deliveries waited on

- [x] 1.1 On dev1, read the journal of the `lagrange-answer-*` units of 2026-11-22 for the Lagrange root and the `BuildLock` holder lines they printed, and record whether they waited on Mix's compile of the project or on a gate of the resumed turn, with the counts and the command, under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. A path `coding-loop/FR-742` does not cover becomes an SCR before 2.1. Verify: the finding and the command are written here. {tokens: 20000} {no-behavior: a measurement} {tier: standard}
  Record: the dev1 journal of 2026-11-22 was not read; the orchestrator's brief of 2026-12-24 gave its figures from host 178 in its place. There the RESHER watch restarted by exit 75 at 01:53, 02:55, 08:50, 12:15 and 13:16 and recorded no event for 25 to 47 min after each; at 13:36 a child `mix` of the watch was compiling and nothing else ran. So the wait is the watch's own fetch and compile inside its tick, not a delivery's gate. Which lock the deliveries of 2026-11-22 waited on stays unknown. `coding-loop/FR-742` as written keeps that wait: SCR-002.

## 2. Deps and build before starts

- [x] 2.1 Write `coding-loop/FR-741/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs` over a checkout built with git in a temp dir, a stubbed `:deps_get` and a stubbed start; S1 is red on the base, which fetches nothing after a follow. Then add the stamp check to `Watch.tick/2` before starts, write the stamp in `Pin` and `setup`, keep the `deps:` item and pass `--no-deps-check` while it is open. Oracle: a check that compares the lock with `HEAD~1`'s lock instead of the stamp misses a move of two commits and is caught by S1 with a two-commit follow. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/deps_stamp_test.exs test/lagrange/loop/watch_pin_test.exs` green.
  Record: built beside the ticks instead of before the starts (`Lagrange.Loop.NextBuild`, SCR-001, SCR-003). Tests run with a stubbed `mix deps.get` and `mix compile`; that Mix takes the swapped build as current is not proven here and is the live check's.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/next_build.ex:110 -- the tick waits for the preparation to end
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:122 -- a move onto a new pin stops no tick, start or delivery and switches once it is built
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/next_build.ex:126 -- an overtaken preparation is kept
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:122 -- the same test
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/next_build.ex:194 -- deps of another lock are taken as fetched
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:71 -- a lock moved by a landing two commits back is fetched once, then the watch restarts
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex:171 -- a failed preparation holds the tick
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:168 -- a new pin that does not compile leaves the old build running with one item
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:3842 -- a command beside another build goes through Mix's deps check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_stamp_test.exs:97 -- a failed fetch is named and a delivery starts on the deps there are
- [x] 2.2 After 1.1 and 2.1, write `coding-loop/FR-742/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/delivery_build_test.exs` with a stubbed compile counter and a stubbed unit starter that records each command; S1 is red on the base, which starts deliveries that compile. Then compile once in the tick after a move and start deliveries without the compile. Oracle: a watch that compiles on every tick runs the compile of S2 and is caught. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/delivery_build_test.exs test/lagrange/loop/watch_deliver_test.exs` green.
  Record: the one compile runs beside the ticks and the deliveries start in the first tick (SCR-002).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/next_build.ex:110 -- the tick waits for the compile to end
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_build_test.exs:32 -- two deliveries after a move start side by side while one compile runs
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex:82 -- an unmoved checkout is prepared at every tick
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_build_test.exs:58 -- an unmoved checkout is not compiled again

## 3. The host writes the stamp

- [x] 3.1 After 2.1, write the stamp in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml` after a successful setup, with a role test in `packages/lagrange_host/test/loop_host_roles_test.exs` that asserts the step and its file. Verify: `cd packages/lagrange_host && mix test test/loop_host_roles_test.exs` green. {tokens: 15000} {no-behavior: a role step that writes a file the loop reads; graded by 2.1} {tier: standard}
  Record: the test is in `packages/lagrange_host/test/loop_setup_on_move_test.exs`, which runs the setup step's shell; `loop_host_roles_test.exs` is about Postgres and is tagged `:local_play`. 2 tests pass.

## 4. Gates

- [x] 4.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-the-loop-checkout-ready-before-a-command-runs --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
