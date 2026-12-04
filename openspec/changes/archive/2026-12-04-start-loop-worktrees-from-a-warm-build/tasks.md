## 1. Measure first

- [x] 1.1 Write `coding-loop/FR-451/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/prepared_event_test.exs`; red while no `prepared` event exists. Then record `wall_ms`, `cpu_ms`, `source` and hit around `Worktree.prepare/2` and print the report by design D8. Run it on the loop host for 30 cold preparations and write the median and 90th percentile with `MEASURED <date>` into `docs/agents/measurements.md` as the baseline (SCR-002). Verify the file's tests. Oracle: an event written before the compile ends fails S1's wall assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex -- the event cost measured before the steps ran
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepared_event_test.exs -- "a take from a seed records one event with its wall and CPU time, source and hit"
  Verified: the code is on `main` (`913edd5def`); the file passes, 4 tests. With the fault (the cost measured around a no-op before the steps) S1 failed at prepared_event_test.exs:54, `wall_ms` 0 for 32000. Baseline MEASURED 2026-11-15 (median 1631 s, 90th percentile 2315 s) in `docs/agents/measurements.md`, not the proposal: SCR-002.

## 2. The warm seed

- [x] 2.1 Write `coding-loop/FR-446/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs`; red while no seed exists. Then add `Lagrange.Loop.Warm` with the key, `COMPLETE` by rename and manifest, one writer per key, pruning, by designs D1 and D4. Verify the file's tests. Oracle: a `COMPLETE` written before the copy ends fails S2; a key without the Elixir version leaves S1's two-version variant on one key.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- `COMPLETE` sealed before the copy
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs -- "a fill that stops part way leaves no COMPLETE"
- [x] 2.2 Have the watch build the seed of the base's key after each landing. Verify with a watch test that a landing which changes `mix.lock` leaves a complete seed for the new key. Oracle: a watch that builds on every tick fails the one-writer assertion of 2.1's S1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- `refresh/4`, which the watch calls each tick, built the seed on every tick
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs -- "the watch builds the seed of a landing that changed mix.lock, once"

## 3. Slots

- [x] 3.1 Write `coding-loop/FR-447/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/slot_test.exs`; red while `Worktree.create/5` adds a path per loop. Then add the pool, take and return by design D2 and D3, and route `create/5`, `checkout/4` and the prepush checkout through it. Verify the file's tests and the existing `worktree_test.exs` unedited. Oracle: a take that skips the clean fails S2; one that moves the slot to the loop's path fails S1's path assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- the clean step replaced by a status read, so untracked files stayed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/slot_test.exs -- "no file of the last loop crosses into the next, but deps and the build stay"
- [x] 3.2 Seed a new slot from the seed by design D3, with the link repair of `resolve-a-cloned-builds-links`. Verify a slot built from a seed passes `mix compile` with no dangling `_build` link. Oracle: a copy that follows links fails the link assertion.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- the link repair of `seed_slot/4` skipped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/slot_test.exs -- "a slot seeded from the seed holds deps hard-linked and build links inside it"

## 4. Offline fetch

- [x] 4.1 Write `coding-loop/FR-448/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/offline_fetch_test.exs`; red while `deps.get` always uses the network. Then run it with `HEX_OFFLINE=1` on a hit and fall back once on a miss by design D5. Verify the file's tests. Oracle: a fallback that retries in a loop fails S2's count.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/worktree.ex -- `HEX_OFFLINE` not exported
  Caught-by: packages/lagrange_loop/test/lagrange/loop/offline_fetch_test.exs -- "a hit fetches offline and touches no network" and "a seed missing a package fetches offline once, then once over the network"

## 5. Reaping

- [x] 5.1 Write `coding-loop/FR-449/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/reap_slots_test.exs`; S1 is red while `Gc` knows no slots. Then return the slots of ended loops, keep a parked run's, by design D6, and extend `gc --dry-run`. Verify the file's tests and `gc_parked_test.exs` unedited. Oracle: a `Gc` that reads only the loop's outcome returns the parked slot and fails S2.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- the parked filter dropped for slots
  Caught-by: packages/lagrange_loop/test/lagrange/loop/reap_slots_test.exs -- "an ended loop with a waiting run keeps its slot"

## 6. Concurrent commands

- [x] 6.1 Write `coding-loop/FR-450/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/private_build_test.exs`; red while every command waits on the lock. Then add the read-only declaration to `.gatehouse.exs` and the private build path by design D7, after `build-one-checkout-safely-from-parallel-commands` has landed. Verify the file's tests. Oracle: a private build for a writing command fails S2.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/private_build.ex -- every command treated as read-only
  Caught-by: packages/lagrange_loop/test/lagrange/loop/private_build_test.exs -- "a command not declared read-only keeps _build and waits on its lock"
  Verified: the file's 4 tests red before `Lagrange.Loop.PrivateBuild` existed, green after; with the fault, S2 failed at `assert env == []` (the writing command got a `MIX_BUILD_PATH`). The gate test files and `config_dir_test.exs` pass (49 tests) with `TMPDIR` private: on 130 `/tmp/lagrange-gates` is dev1's, so 6 `gate_route_test.exs` tests fail for dev2 on the base too. `loop: [read_only: ["openspec_check"]]` in `.gatehouse.exs`; `Lagrange.Loop.Gate.check/4` runs a local gate through it.

## 7. Prove the thresholds

- [x] 7.1 On the loop host, after tasks 1 to 6, read 30 or more `prepared` events and check the thresholds of design.md (median wall 60 s, p90 180 s, CPU 40 percent of cold, hit rate 90 percent, disk bound). Write the numbers with `MEASURED <date>` into `docs/agents/measurements.md` (SCR-002). {no-behavior: measurement; no logic}
  Verified: MEASURED 2026-11-23 in `docs/agents/measurements.md`, the record of both measurements by SCR-002. Lagrange misses three thresholds: slot wall median 67.1 s, 90th percentile 249.8 s, hit rate 49.8 %; `_loop/warm` holds 6 keys over the bound 4. RESHER misses the hit rate only (64.6 %).

## 8. Gates

- [x] 8.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate start-loop-worktrees-from-a-warm-build --strict` and `mix gatehouse.handback`. Verify each exits 0. {no-behavior: gate runs; no logic}
  Verified: by the owner's brief of 2026-11-24, the check host's lane gate stands for this list: `lagrange-lane-gate lagrange precommit` on 178.172.172.255, 2026-11-23, of `origin/main..80d63783f2` (tree `ef605a6f48`), "precommit: green on base main at 8712d72ee"; `tree_guards` ran in it, `proposal_checks` was unaffected by the diff. `openspec validate start-loop-worktrees-from-a-warm-build --strict` valid on 130. `mix gatehouse.handback` not run here, by the brief.
