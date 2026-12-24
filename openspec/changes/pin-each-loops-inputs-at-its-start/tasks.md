## 1. The pin

- [x] 1.1 Write `coding-loop/FR-298/S2`, `coding-loop/FR-298/S6` and `coding-loop/FR-298/S7` first in `packages/lagrange_loop/test/lagrange/loop/pinned_inputs_test.exs`; red while `Loop` has no `rebase` action. Then add `lock`, `config` and `code`, the `rebase` and `relock` actions and the migration by design D1, pin at `Watch` launch and at `run` start, and move the pin forward after each of the four merges by design D3. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/pinned_inputs_test.exs`. {tokens: 50000}
  Fault-injection plan: merge the base without calling `rebase`; S2 fails on the stored pin. Move the pin only in `bring_base/4`; S6 and S7 fail on the stale pin. Move it to every merged commit; S7 finds the pin at G.
  Oracle: the stored `Loop.commit` read through `Ash.get!`, and the `base_merged` event's two commits.
  Fault-injection: (a) the pin never moves (no `rebase`, the base); (b) the pin moves only in `bring_base/4`; (c) `bring_base/4` moves the pin to every commit it merges.
  Caught-by: (a) coding-loop/FR-298/S2, S6 and S7 "the landing's rebase moves the pin forward before the grade" (stored pin still A or B); (b) coding-loop/FR-298/S6 and S7 "the landing's rebase ..." (stale pin at the check); (c) coding-loop/FR-298/S7 "a merge of origin/green older than the pin leaves the pin" (pin at G) and S2, pinned_inputs_test.exs.
  Verified 2026-11-26 on lane/livefix4-1126: pinned_inputs_test 6 green (S2, S6, two S7 tests at the four merge sites: the runner's merge, a conflict merge a turn finished, the `origin/green` merge and the landing's rebase; the two S5 tests). The pin moves in `Runner.pin_forward/3` before each check, to the newest base commit `HEAD` holds (`Inputs.forward/3`), recorded as `base_merged` with `pinned_from` and `pinned`; the runner's own merge folds them into its `base_merged` event. Until task 2.1, a check still receives the base's name, which resolves to the pinned commit in these scenarios. `relock` and `code` are added unused, for 2.x and 4.x. Regression: 79 files (3.1's set plus green_start, land_*, finish_*, answer_*, rehearsal_*, repair, gate_check, plan_approval, passing_start, fork_point), 322 of 324 green; the two red are line_affinity FR-349/S3 and plan_approval FR-018/S1, red on the base in earlier lanes (one start fewer at load 60+).

## 2. Checks read the pin

- [ ] 2.1 Write `coding-loop/FR-298/S1` first in `packages/lagrange_loop/test/lagrange/loop/simulation_test.exs`, with the world moving `main` by 1350 files mid-task; red while the gate gets `--base main`. Then route every check through `Base.pinned/1` and `Base.fork/2` by design D2. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 60000} {tier: standard}
  Fault-injection plan: let `PlanCheck` resolve the base name again; S1 fails on findings naming the moved files and on the token bound.
  Oracle: the gate argv recorded by the world's fake gate, and `git grep -n "st.base" -- packages/lagrange_loop/lib/lagrange/loop/runner` printing only message and land lines.
- [x] 2.2 Write `coding-loop/FR-298/S3` and `coding-loop/FR-298/S4` first in `pinned_inputs_test.exs`; red while the check runs on the moved lock and the answer reads the worktree's settings. Then add the lock check and the pinned settings by designs D3 and D4, and move the settings hash with the pin in `Inputs.forward/3` (SCR-003), with `coding-loop/FR-298/S2`'s test asserting the moved hash after a merge that changes `.gatehouse.exs`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/pinned_inputs_test.exs`. {tokens: 50000}
  Fault-injection plan: record `lock_moved` without fetching; S3 fails on the fetch the fake prepare records. Read settings from the root; S4 runs G2.
  Oracle: the fake prepare's call log, and the gate names the fake gate ran.
  Fault-injection: (a) `lock_moved` recorded without the fetch (the plan's first fault); (b) the pinned hashes taken over trimmed text; (c) the answer reads the root's settings (the plan's second fault); (d) `Inputs.forward/3` moves only `commit`, as before SCR-003; (e) the settings are loaded whatever their hash; (f) `base_merged` names no settings hashes.
  Caught-by: (a) coding-loop/FR-298/S3 (no `{:fetched, "l2\n"}`); (b) coding-loop/FR-298/S3 (a second fetch of "l1\n"); (c) coding-loop/FR-298/S4 "an answer runs on the pinned settings" (the check ran g2) and "settings whose hash differs from the pin leave the run waiting" (the answer ran); (d) coding-loop/FR-298/S2 "merging the base moves the settings hash with the pin" (`config` the old hash); (e) coding-loop/FR-298/S4 "settings whose hash differs from the pin leave the run waiting" (the answer ran); (f) coding-loop/FR-298/S2 "merging the base moves the settings hash with the pin" (no `config_from`), pinned_inputs_test.exs.
  Verified 2026-11-26: the S3 half on lane/livefix6-1126 (31b6650d1, faults a and b there). On lane/livefix7-1126, after SCR-003 option A: pinned_inputs_test 10 green, the three new tests red on the base (the answer ran g2; `rebase` accepted no `config`; the hash did not move). `rebase` accepts `config`; `Inputs.forward/3` writes the hash of `.gatehouse.exs` at the new commit, and `base_merged` names `config_from` and `config` when they differ; `Runner.answer/4` loads the `loop:` settings through `Inputs.settings/2` at the pinned commit, and on another hash records `settings_refused` with `pinned` and `found`, returns an error naming both and leaves the run waiting. A loop that pins no settings reads the root's file as before. Regression: 23 files of answer, base, finish, hand-back, land, offline fetch, pin, runner, subject, orphan resume, worktree prepare, live loop and lease tests, 102 of 102 green.

## 3. The rehearsal

- [x] 3.1 Write `coding-loop/FR-298/S5` first in `pinned_inputs_test.exs`; red while the grader commits `lib/stray.ex`. Then change the rehearsal reuse by design D5. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/pinned_inputs_test.exs`. {tokens: 40000}
  Fault-injection plan: restore the whole-tree commit; S5 finds the file in `git log --name-only`.
  Oracle: `git log --name-only` of the worktree and `git show --name-only` of the run's ref, not the runner's return value.
  Fault-injection: committed the whole tree in the grader (the code before this task).
  Caught-by: coding-loop/FR-298/S5 (pinned_inputs_test.exs, both tests; `git log --name-only main` holds lib/stray.ex).
  Verified 2026-11-25: pinned_inputs, finish_rehearsal, rehearse_once and finish tests 16 green. At the finish no task run is open, so the stray file goes under the loop's run prefix, `refs/loop/<loop8>/rehearsal-<change>`.

## 4. Pinned code

- [ ] 4.1 Write `coding-loop/FR-299/S1` first in `simulation_test.exs`, the world holding a `_build` lock of the root checkout; red while units compile in the root. Then add the key, the build unit, the atomic publish and `unit/4`'s directory, build path and `--no-compile` by design D6, in a product as well as in Lagrange. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 60000} {tier: standard}
  Fault-injection plan: drop `--no-compile`; S1 waits on the lock past its deadline. Build inside the tick; S1's second change starts a tick late.
  Oracle: the unit argv the world's fake `systemd-run` records, and the world's live-loop check.
- [ ] 4.2 Write `coding-loop/FR-299/S4` and `coding-loop/FR-299/S6` first in `packages/lagrange_loop/test/lagrange/loop/pinned_code_test.exs`, with two commits in a test repository and two in a test product repository; red while the key is the commit. Then compute the key from tree hashes, and in a product from the commit its lock pins, by design D6. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/pinned_code_test.exs`. {tokens: 30000} {tier: standard}
  Fault-injection plan: leave a path dependency's tree out of the key; a test commit that changes only that dependency reuses the old build, and a case of S4's file fails. Read the tree hashes in a product; S6 fails on the missing path.
  Oracle: the build units the fake `systemd-run` records.
- [ ] 4.3 Write `coding-loop/FR-299/S5` first in `simulation_test.exs` with the `truncate_build` fault kind of design D8; red while a unit can start from a `.tmp-` directory or a marker. Verify as in 4.1. {tokens: 30000} {tier: standard}
  Fault-injection plan: rename before `chmod -R a-w`; S5 fails on a writable file under `code/K`. Write into `code/K` directly; S5 fails on a unit started from a partial directory.
  Oracle: the file list and modes of `code/K` against a clean build of K.
- [ ] 4.4 Write `coding-loop/FR-299/S2` and `coding-loop/FR-299/S3` first in `pinned_code_test.exs`; red while `MIX_ENV` is passed and `gc` keeps checkouts. Then drop `MIX_ENV` from `@passed` and add the `gc` sweep. Verify as in 4.2. {tokens: 30000} {tier: standard}
  Fault-injection plan: keep `MIX_ENV` in `@passed`; S2 sees `dev` in the coder's env. Skip the running-loop check in `gc`; S3 removes K2.
  Oracle: the env the fake agent records, and `File.dir?` on each directory.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `mix openspec.check`. Verify both green.
