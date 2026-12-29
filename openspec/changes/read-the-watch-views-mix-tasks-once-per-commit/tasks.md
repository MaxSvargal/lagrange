## 1. Measure

- [x] 1.1 {tokens: 30000} With a counting `git` first on the PATH, run one `Lagrange.Loop.Watch.tick/2` on a fixture repository with 1, 5 and 20 waiting runs and record in design.md, with `MEASURED <date>` and the load, the `git` calls by subcommand and the tick's wall time. Verify the record names all three counts. {no-behavior: measurement only}
  Verify: MEASURED 2026-12-05 on the owner's Mac (14 cores, load average 11.9, 8.1, 6.8), base 1079e023a6, `Lagrange.Loop.Case.tick/2` twice on one fixture repository per count, the second tick on an unmoved base. Recorded here, not in design.md: the lane rules forbid editing an approved change's design.
  - 1 waiting run: first tick 991 ms, `grep` 2, `rev-parse` 17, `remote` 3, `log` 2, `ls-tree` 2, `show` 2, `worktree` 1; second tick 517 ms, `grep` 2, `rev-parse` 15, `remote` 3, `log` 2, `ls-tree` 2, `show` 2, `checkout` 1, `clean` 1.
  - 5 waiting runs: first tick 1206 ms, `grep` 10, `rev-parse` 18, others as above; second tick 665 ms, `grep` 10, `rev-parse` 16.
  - 20 waiting runs: first tick 1713 ms, `grep` 40, `rev-parse` 18; second tick 1181 ms, `grep` 40, `rev-parse` 16.
  `git grep` is 2 per waiting run on every tick; it is the only call that grows with the runs.

## 2. Times and reading

- [x] 2.1 {tokens: 60000} Write `coding-loop/FR-418/S1` first in `packages/lagrange_loop/test/lagrange/loop/watch_tick_timing_test.exs`; red on the base (no phase times). Then time the phases by design D3. Verify S1 and `watch_test.exs`. Oracle: a summary that prints `tick` alone fails S1.
  Verify: S1 red on the base (no phase in the line), then `watch_tick_timing_test.exs`, `watch_test.exs`, `watch_slot_room_test.exs` and `watch_pin_test.exs` pass (16 tests). The clock option is `:tick_clock`, since `:clock` already reaches the runner.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the decision keeps no phase times, so the line prints `tick` alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_tick_timing_test.exs -- "coding-loop/FR-418/S1 the summary line names the tick and each phase in whole ms" (left: ["tick"])
- [x] 2.2 {tokens: 90000} After 2.1, write `coding-loop/FR-417/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/watch_defined_cache_test.exs`; S1 and S2 red on the base (10 and 2 greps). Then pass the set through `Ready.tasks/4`, `Tasks.pick/3` and `Inbox.withdraw/3` and keep it per commit by design D1 and D2. Verify S1 to S4, `ready_test.exs` and `ready_skip_test.exs`. Oracle: a key of the view path alone passes S1 and S2 and fails S3; a memo inside `Ready` keyed by tree path fails S4.
  Verify: S1 and S2 red on the base (10 greps each, S3 and S4 green), then `watch_defined_cache_test.exs`, `watch_tick_timing_test.exs`, `ready_skip_test.exs`, `withdraw_test.exs` and `watch_test.exs` pass (13 tests), `gatehouse_openspec` `ready_test.exs` passes (10 tests), `mix compile --warnings-as-errors` is clean.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the reading keyed by the view path alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_defined_cache_test.exs -- "coding-loop/FR-417/S3 a new commit is read again"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the tick withdraws without passing the reading
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_defined_cache_test.exs -- "coding-loop/FR-417/S1 five waiting runs, one reading" and "coding-loop/FR-417/S2 an unmoved base reads nothing"
- [x] 2.3 {tokens: 20000} After 2.2, repeat 1.1 and record the counts beside the first ones in design.md. Verify an unmoved base shows 0 `git grep`. {no-behavior: measurement only}
  Verify: MEASURED 2026-12-05 on the owner's Mac (14 cores, load average 18.8, 14.9, 10.4), the same harness as 1.1 on d6bbbb4962, recorded beside 1.1's figures here for the reason given there.
  - 1 waiting run: first tick 1009 ms, `grep` 2; second tick 477 ms, `grep` 0.
  - 5 waiting runs: first tick 1146 ms, `grep` 2 (from 10); second tick 697 ms, `grep` 0 (from 10).
  - 20 waiting runs: first tick 1122 ms, `grep` 2 (from 40); second tick 581 ms, `grep` 0 (from 40).
  Every other subcommand's count is unchanged from 1.1. An unmoved base shows 0 `git grep`.
- [x] 2.4 {tokens: 60000} After 2.3, write `coding-loop/FR-417/S5` and `S6` first in `packages/lagrange_loop/test/lagrange/loop/watch_base_reads_test.exs` (SCR-001); red while a first tick opens each change's files more than once. Then let `see/3` of `Lagrange.Loop.Watch` read a base inside one `Gatehouse.SourceCache` memo and keep parsed YAML by its content. MEASURED 2026-12-28 on the Lagrange tree (1096 changes, 962 picks, host load 140): 118 s before (tree 37, roadmap 45, reads 32, picks 3); 28.7 s after with an empty cache and 19.5 s on a restart.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_base_reads_test.exs test/lagrange/loop/watch_read_parse_once_test.exs test/lagrange/loop/watch_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `see/3` reads the base outside the memo
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_base_reads_test.exs -- "a first reading of the base opens each file of the view once" (a file is opened more than once)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metadata.ex -- the metadata is parsed past the kept YAML
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_base_reads_test.exs -- "a restarted watch parses the metadata of a changed change alone"

## 3. Gates

- [x] 3.1 {tokens: 20000} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate read-the-watch-views-mix-tasks-once-per-commit --strict`. Verify each exits 0. {no-behavior: gate runs}
  Lane run 2026-12-05 on b3ff27856d: `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0, `openspec validate read-the-watch-views-mix-tasks-once-per-commit --strict` exit 0. `mix precommit` is left to the orchestrator at landing.
  Orchestrator landing 2026-12-05 on 3846b19092 (with the pushed-tree and watch-views lanes merged): `mix precommit` exit 0, `mix openspec.check` exit 0, `mix gatehouse.openspec.ids` 0 collisions.
