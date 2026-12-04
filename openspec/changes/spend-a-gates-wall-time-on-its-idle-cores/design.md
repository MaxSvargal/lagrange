## Context

See proposal.md, Why. What the code does today, read on base `107a1e33`:

- **The budget is read once per gate VM.** `Gatehouse.Tests.Lanes.budget/1`
  (`lanes.ex:844-861`) computes `Gatehouse.Budget.plan/2` and keeps it in
  `:persistent_term`; `lane_slots/1` (`lanes.ex:736-755`) builds the slot
  pool with `units: plan.units`. The CPU bound is `div(total_cases, 4)` with
  `total_cases` a case and a half per idle scheduler (`budget.ex:70-71`,
  `:114-117`): 5 idle schedulers give 7 cases and 1 lane, 8 give 12 cases and
  3 lanes, exactly the two budget lines measured. The idle share is one
  250 ms sample of `/proc/stat` (`budget.ex:191-198`) taken while other gate
  steps run beside the suites.
- **The pool rechecks memory, never CPU.** `room?/2` (`lanes.ex:833-841`)
  refuses once `held >= units`; only free memory is reread, every 2 s.
- **One lane means no partitions and chained ranks.** `partitions/1` is the
  lanes at once (`lanes.ex:877-878`), so with 1 unit no directory splits.
  `affected_lanes/3` builds one lane per directory and rank (`-rN`,
  `Risk.named/2`), and `Risk.after_lanes/1` (`risk.ex:171-188`) makes a lane
  that shares directory, partition and arguments wait for the earlier one to
  end. So a package's ranks run one after another: gatehouse-r4 starts only
  when r0 to r3 have finished.
- **"still running" counts waiting lanes.** `await_side_by_side/3`
  (`lanes.ex:1048-1077`) prints every unfinished task, including tasks
  blocked in `take_after/2` or waiting for a slot. That is the "5 lanes still
  running" beside one working VM.
- **Predictions.** `Affected.balanced/3` (`affected.ex:280-300`) counts a
  file with no row as the median of the tier's rows; `async_weighted/4`
  (`affected.ex:304-311`) divides an async file's time by `--max-cases`. A
  lane's VM start and compile, and the lanes waiting behind a chain, are in
  no prediction. Lane rows are keyed by a digest of the lane's file set
  (`affected.ex:131-135`), which rarely recurs. Nothing records predicted
  against actual.
- **Durations.** The recorder times each module from `module_started` to
  `module_finished` (`recorder.ex:66-81`, `:118-121`) into `:plain` or
  `:machine_global` rows, and each test into `:tests` rows; the store keeps
  five samples and reads their median (`store.ex:72-118`).
- **The cgroup ceiling is not seen.** `Budget.linux_available/0`
  (`budget.ex:241-253`) reads `/sys/fs/cgroup/memory.max`, the root
  group's path. Under systemd on cgroup v2 the root group has no
  `memory.max`, and a run inside `prepush.slice` never reads its 14G/18G
  (read in code; task 1.1 checks it on the host). `memory.high` is read
  nowhere.
- **Tiers.** `Ops.Lanes.due_tier/4` (`ops/lib/lanes.ex`) returns one lane per
  tag and directory holding every due file; its async Molecule modules run
  together only up to the lane's `--max-cases`, and the tier lanes only up to
  the cached units. `Gatehouse.HeavyRun.Turns.count/0` (`testing/FR-1094`)
  bounds concurrent scenarios by the Docker VM, not by the run's slice.
- **Gate slots and the host.** `priv/mix/gate_slot.exs` (`testing/FR-1181`)
  holds the workstation's slots; `Gatehouse.Handback` reads `handback:
  [host:, path:, remote:]` (`handback.ex:278-292`) and runs the heavy tiers on
  the host by `lagrange-prepush` (`testing/FR-1211`). A `mix precommit` has no
  host path.

## Measurements

MEASURED 2026-11-13 by the orchestrator, unless the row says "read".

| What | Figure | How |
|---|---|---|
| Loop host size | `dev1@130.17.17.61`, 16 cores | `nproc` on the host |
| Idle during the affected step of prepush `107a1e33` | 91-92% idle, 0 iowait, load 4.5-5, step at 2289 s and still running | `vmstat 1 3` and `uptime` on the host during the step |
| Work in that step | 5 lanes reported "still running"; one `mix test` beam at 24% of a core in the prepush cgroup | the step's progress line in the unit's log; `systemd-cgls` and `ps -o pid,pcpu,args` over the `lagrange-prepush-*` unit's cgroup |
| Cores spent by 14 server prepushes, 2026-11-12/13 | CPU over wall 1.1 to 6.0 cores, median about 1.7 | `journalctl --user -u lagrange-prepush-*`: "Consumed ... CPU time" divided by the time between the Started and the stop lines |
| Examples | `d5df6f58` 18.6 min wall, 26.4 CPU-min; `809fd2fb` 23.3 wall, 140 CPU-min; nightly full `223b3096` 47 wall, 51 CPU-min (about 1.1 cores) | as the row above |
| Budget lines | "lanes 1 (cpu-bound: 5 of 16 schedulers idle, 7 cases at 4+ a lane)"; "lanes 3 (cpu-bound: 8 of 16 schedulers idle...)" | the `budget:` line each step prints, from the prepush logs |
| Durations store | 1502 files, 6842 s serial; `lagrange_host` 3067 s of it | counting the `:plain` rows of `<git-common-dir>/lagrange-test-durations` and summing their medians |
| Slowest files | `loop_host_prepush_test.exs` 857 s (31 tests, `local_play`, one module, so serial); `loop_host_checkouts_test.exs` 626 s (16 tests, 29 converge calls) | the same rows; test counts and `converge` calls by `git grep` on the files |
| A gatehouse rank lane | "Finished in 177.3 seconds (21.6s async, 155.6s sync)" | the lane's log, ExUnit's summary line |
| Prediction miss | gatehouse-r4 predicted 154 s; the step ran 38+ min | the lane's `predicted N s` line and the step's progress line |
| Workstation | owner's Mac, 14 cores, load 15-18 while lanes waited 12-25 min for its single gate slot; the server mostly idle at the same time | `uptime` on the Mac; the gate slot's wait line in lane transcripts; `vmstat` on the host |
| Lower bound of a full run on 16 cores | 6842 s / 16 = 428 s, but no less than the 857 s of the longest serial file | arithmetic over the store rows above (derived, not measured) |
| Base for task 7.1: prepush of `aaee19ef` on dev1, with 1.1 to 2.2 landed | 2601 s of wall against a bound of 1157 s; 3.5 cores busy on average; 1744 s of idle cores beside waiting lanes. MEASURED 2026-11-15 by the orchestrator | the orchestrator's report of that prepush's log (the lines task 1.3 and 2.2 added) |
| Task 5.2: `LAGRANGE_TOPOLOGY_CONTAINER=1 mix test.tiers` on the base, nightly `bb645fdc` of 2026-11-16, before 5.1 landed | about 3,970 s of wall (last progress line `[3965s]`); CPU over wall 0.8 cores, containers not counted (the base cannot read the engine's CPU); 4 items at once, one per directory, all started together; 1 lane red (`backups_container_test.exs`). MEASURED 2026-11-17 | the tier step's progress and summary lines in `~/loops/logs/prepush-bb645fdc.log` on dev1, the `--nightly` run of a `lagrange-prepush` unit |
| Task 5.2: the same on this change's head, nightly `7ae68a9f` of 2026-11-17, with 5.1 landed | about 5,950 s of wall (last progress line `[5944s]`, after two red items reran alone); CPU over wall 1.2 cores with containers counted, 5,590 s of it in containers, 4,047 s of idle cores beside waiting lanes; most items at once 3, held there by the Docker turns, over 10 items; 2 items red (`host_loop_molecule_test.exs:66`, `host_loop_topology_test.exs:14`). MEASURED 2026-11-17 | as the row above, `~/loops/logs/prepush-7ae68a9f.log` |

The unit's "Consumed CPU time" leaves out containers of the rootless engine,
which run in the engine's own scopes (`give-the-main-proof-priority-on-a-loop-host`,
Non-Goals). The nightly's 1.1 cores therefore understates its container
work; `testing/FR-1246` makes the step count both.

## Goals / Non-Goals

**Goals:** a test step keeps admitting work while cores and memory are free;
its wall time approaches the total over the lanes it could run, bounded by
its longest item; every figure that proves it is printed by the gate itself.

**Non-Goals:** a scheduler daemon; per-test CPU accounting; changing ExUnit;
converting tests (proposal, Non-Goals).

## Decisions

- **D1. The pool admits by live readings, the plan only seeds it.**
  `slot_pool/1` keeps its queue and memory check, drops the fixed `units`
  as a ceiling and uses the machine cap of `testing/FR-901` instead. On each
  give and each 2 s recheck it reads the idle cores (Linux: two `/proc/stat`
  reads 1 s apart, kept by a sampler process so no admission sleeps; macOS:
  the same `top -l 2` reading on a 5 s cadence) and admits while idle less
  one per lane in the 30 s settle window and one for the new lane stays at
  least one above `tests: [headroom:]` (default 2). `budget/1` stays cached,
  but only as the first lane's `--max-cases` and the database bound; each
  later lane's `--max-cases` is the `testing/FR-901` case formula over the
  idle cores at its own start. *Alternative:* recompute the whole plan per
  lane. Rejected: the plan's other bounds (disk, Docker, DB) do not move
  inside a step, and the CPU is the only one read wrong.
- **D2. Memory is the lowest room up the run's own cgroup.** On Linux, read
  `/proc/self/cgroup`, walk from the run's group to the root, and take for
  each level with a numeric `memory.high` or `memory.max` the room
  `limit - memory.current`; free memory is the least of those and
  `MemAvailable`. `memory.high` counts because the kernel throttles there,
  and a throttled lane is the timeout `give-the-main-proof-priority-on-a-loop-host`
  sized the slice to avoid. *Deviation (2026-11-15):* the used figure is
  `memory.current` less `inactive_file` from the group's `memory.stat`,
  not `memory.current` alone. Measured on the gate host: `prepush.slice`
  had high 15.0 GB and current 9.99 GB, with anon 1.04 GB, inactive_file
  6.77 GB and active_file 0.63 GB; the room read 5.0 GB and the budget
  planned one lane on 14 idle cores for a 47 min prepush, while after a
  manual `memory.reclaim` current read 3.16 GB. Page cache is reclaimable,
  so it is not use. `active_file` stays counted, to be conservative; a
  missing `memory.stat` or `inactive_file` line keeps `memory.current`
  whole. *Alternative:* a role-written env var with the
  slice size. Rejected: a second source that drifts from the unit file.
- **D3. One queue of items; partitions are handed out, not fixed.** The
  lanes of a step become items of one directory and one rank, cut by
  `Affected.balanced/3` to at most the step's share (predicted total over
  the machine cap). The queue is sorted by `{rank, -predicted}`. A
  directory keeps a pool of partition numbers; an item takes the lowest one
  no running item of that directory holds and sets `MIX_TEST_PARTITION` to
  it, so `Risk.after_lanes/1` is no longer needed except for the
  machine-global lane, which keeps running alone. This is the run-time form
  of `testing/FR-1220`'s pack: the order and the split of long files are
  FR-1220's, the assignment to a worker happens when a slot frees. The two
  agree whenever predictions hold, and the run-time form wins when they do
  not. *Alternative:* a static pack into N workers. Rejected: N is what D1
  makes variable.
- **D4. How the rank rule and longest first compose.** Rank governs start
  order (`testing/FR-1073` unchanged: last run's failures, then the change,
  then by distance), longest first breaks ties within a rank across every
  package and tier. Because a freed slot starts the next item at once, a
  lower rank delays a higher rank's start only by the admissions it takes,
  not by its run time, which is what the chain costs today. The first
  failure still stops new items (`testing/FR-1073/S4`). The remaining loss
  is a long item of a late rank starting after the short items of earlier
  ranks; the step's bound (`testing/FR-1243`) makes it visible, and the
  item cut of D3 keeps it under the share.
- **D5. Prediction model and its check.** An item's prediction is the sum
  of its files' recorded times (async ones over the cases its lane will run,
  as today), plus the directory's start cost, scaled by the median of the
  directory's last five actual-over-predicted ratios. A file with no row is
  its `test` count (static count of `test "` and `property "` in the file)
  times the directory's median per-test time from the `:tests` rows, else
  the store's. Each finished item writes a `:prediction` row (directory,
  predicted ms, actual ms) through `Store.record_duration/4`, keyed by
  directory so it recurs, unlike today's file-set digest.
  *As built (task 3.1):* the directory is the lane's directory (the base
  lane's `app_dir`), for the `:prediction` rows and for the per-test median
  alike. A row holds three figures: the files' prediction before scaling,
  the scaled prediction the lane printed, and the actual time. The scaling
  ratio is actual over the files' prediction, so a directory that keeps
  running three times slow stays scaled by three instead of swinging back
  once its scaled predictions start to hold; the factor check and the
  report read actual over the scaled prediction. No separate start cost is
  added: a lane's actual time includes its VM start and compile, so the
  ratio carries it. Only a lane that passed writes a row, since a failed
  lane stops early. A file that defines no test counts as one test, and a
  store with no recorded test at all counts 100 ms a test. With no
  `prediction_factor` set the factor is 2, the recommendation of Open
  Question 3, until task 7.1 sets the target.
- **D6. CPU over wall is measured by the run, for the run.** `Gatehouse.Tests.Watch`
  already walks each lane's process tree for its RSS cap; it also sums the
  tree's CPU time (`ps -o time`) at each sample. On Linux the step also
  reads `cpu.stat` `usage_usec` of its own cgroup at start and end, which is
  exact for the lanes; for a tier step it adds the CPU of the engine's
  container scopes its scenarios started (`systemctl --user show -p
  CPUUsageNSec` per scope, or `docker stats --no-stream` where there is no
  user manager). The step writes the ratio and the idle-while-queued seconds
  into its `gate_step` event, where `testing/FR-1219` and the weekly report
  already read events.
- **D7. Tier items by scenario.** `due_tier/4` groups its due files by the
  scenario names `scenarios/1` already reads from each file; files with no
  literal name stay one item of their own. Each item is a lane in the step's
  queue with cost `GATEHOUSE_DOCKER_SCENARIO_GIB` plus `unit:lane`, admitted
  under D1 and D2, and the item's `mix test` still takes a Docker turn
  (`testing/FR-1094`) for each scenario, so the two bounds compose: memory
  decides how many items start, turns decide how many scenarios are inside.
  Containers sit outside `prepush.slice`, but their declared memory is
  counted against its room, because the role sized the slice for the whole
  prepush (Open Question 6).

  *As built (task 5.1):* the split runs in `due_tiers/1` on each lane
  `due_tier/4` returns (`Ops.Lanes.scenario_items/2`), so `due_tier/4` keeps
  its one-lane answer. Files whose names overlap join one item; a lane of one
  item keeps its name, items of more are named `<lane>-<scenarios>` and run
  with the pooled partition, so `Risk.after_lanes/1` does not chain them.
  Each item's env names its scenarios in `GATEHOUSE_TIER_SCENARIOS` (`*` for
  the files with no literal name, one turn). The pool admits an item only
  when its scenarios fit the free Docker turns and its cost, `unit:lane`
  plus `GATEHOUSE_DOCKER_SCENARIO_GIB` a scenario, fits the room; the
  container share stays counted while the item runs, the lane share only in
  the settle window. The step prints the most items it held at once and the
  bound that held the queue there. For D6 the container CPU is read once at
  start and end as `usage_usec` of `user.slice` under the run's user
  manager, where the rootless engine puts its scopes, instead of a call per
  scope; other units in that slice count too, and off a user manager the
  line says the engine's CPU is unread.
- **D8. The precommit seat is a bundle over SSH.** The workstation side, in
  `priv/mix/gate_slot.exs`: once a precommit waited `tests: [offload_wait:]`
  (default 60 s) or the one-minute load is above the core count, it runs
  `git stash create` (a commit object, the shared stash stack untouched),
  `git bundle create - BASE..TMP` with `BASE` the newest commit the host's
  mirror holds (`git ls-remote` of `handback: [remote:]`), and pipes it to
  `ssh HOST lagrange-lane-gate PRODUCT` with the existing `handback:` host.
  The host side (`deployment/FR-370`) unbundles into a seat clone, checks out
  the tree, runs `mix precommit` in `systemd-run --user
  --slice=lagrange-runs.slice`, streams the log and returns the status;
  exit 75 means busy. On a pass the workstation runs `mix gatehouse.passed.import
  precommit` for the tree (`testing/FR-1111`). The precommit seat runs at
  the loop's weight, so the main proof keeps its ten-to-one priority
  (`give-the-main-proof-priority-on-a-loop-host`). *Alternative:* push the
  lane branch to the mirror. Rejected: a push is a person's act, and a
  precommit's tree is usually uncommitted. *Alternative:* `rsync` the
  worktree. Rejected: it copies `_build` and `deps` unless filtered, and a
  bundle carries exactly the tree.
  *Host side, as built (task 6.1):* the seats are the rows marked prepush,
  or with `lane_gate: true`, unless `lane_gate: false`; each seat is a clone
  under `~/lane-gate` and a lock directory naming its holder's pid, so a
  holder that dies frees its seat and its unit is stopped. "Idle cores" is
  the core count less the one-minute load: one read, no sample window, and
  on the loop host's measured 91% idle at load 5 it is 11 of 16, so the
  floor of 4 refuses only a host that is really busy. The seats share the
  prepush clones' recorded passes (`deployment/FR-263`).
  *Workstation side, as built (task 6.2):* only a plain `mix precommit`
  (the alias with no arguments) moves, and once per run. The commit is not
  `git stash create`: that leaves untracked files out, so its tree is not
  the tree a precommit verdict is keyed on (`Gatehouse.Gates.tree_hash/1`)
  and a new file would be missing on the host. It is `git commit-tree` on
  HEAD over a tree written from a copy of the index after `git add -A`,
  the same tree the verdict keys; like `stash create` it touches no branch,
  index or stash. A bundle needs a ref, so the commit gets a
  `refs/gatehouse/lane-gate/*` ref that is deleted as soon as the bundle
  is written. The base is the merge base of HEAD and the mirror's branch
  heads that this clone holds. The pass is not imported with `mix
  gatehouse.passed.import`, which keys a pass by commit and runs in the
  compiled project, while the gate slot runs before compile: when the
  host's `runs tree` line names the tree sent, the slot appends that tree's
  `precommit` verdict row (`testing/FR-1033`, with `from:` naming the
  host), the row `mix precommit` reads to report a tree passed (S2). The
  wait is `tests: [offload_wait:]`, which `Gatehouse.Tests.Settings` now
  accepts; the product is `handback: [repo:]` or the last segment of
  `handback: [path:]`.

## Enforcement

Each rule is enforced in the code path that schedules the work (the slot
pool, the queue builder, the tier split, the gate slot script, the host
entry), and graded by the contract's scenario tests. The metrics are
enforced as `warned` step outcomes against targets in `.gatehouse.exs`
(`tests: [targets: [cpu_wall:, wall_factor:, prediction_factor:]]`), and
the measurement tasks (7.x) record the figures with `MEASURED <date>`. A
warning does not fail the gate: a slow machine is a fact to see, not a
defect in the tree (the user rule).

## Reuse record

| Candidate | Decision | Why |
|---|---|---|
| `Gatehouse.Budget` (`testing/FR-901`) | adopt, extend | its bounds and case formula stay; D1 rereads idle CPU, D2 reads the cgroup chain |
| `Gatehouse.Tests.Lanes.slot_pool/1` | adopt, extend | queue, settle window and memory recheck stay; the fixed ceiling goes (D1) |
| `Gatehouse.Tests.Affected.balanced/3`, `longest_first/2` | adopt | the item cut and the order inside a rank (D3) |
| `Gatehouse.Tests.Risk` (`testing/FR-1073`) | adopt; `after_lanes/1` narrowed | ranks unchanged; the chain kept only for machine-global work (D3) |
| `Gatehouse.Tests.Store.record_duration/4` | adopt | prediction rows are one more tier (D5) |
| `Gatehouse.Tests.Watch` | adopt, extend | already samples each lane's process tree; adds its CPU (D6) |
| `mix gatehouse.durations` | adopt, extend | the report already lists files and tests; `--serial` and `--predictions` are two views (`testing/FR-1244`, `FR-1245`) |
| `Gatehouse.Tests.Speed` (`testing/FR-014`) | not adopted | it reads one suite's timing report for `slow:` reasons, not the store across runs |
| `Gatehouse.HeavyRun.Turns` (`testing/FR-1094`) | adopt | scenario turns stay the inner bound (D7) |
| `Ops.Lanes.due_tier/4` and `scenarios/1` | adopt, extend | the scenario names are already read for keys; they also group items (D7) |
| `priv/mix/gate_slot.exs` (`testing/FR-1181`) | adopt, extend | the wait it already measures is the offload trigger (D8) |
| `Gatehouse.Handback` host settings, `lagrange-prepush`, `mix gatehouse.passed.import` | adopt | same host, same SSH path, same import; only the precommit entry is new (D8) |
| `Gatehouse.Tests.Load` | not adopted | synthetic load for flake runs, not a reading of real load |
| `schedule-gate-work-by-measured-cost` `testing/FR-1220` | build on | D3 runs its pack as a queue; this change adds no second pack. FR-1220 is not built, so task 2.1 runs the queue on the existing `Affected.balanced/3` and `longest_first/2`; not a `depends_on` edge since 2026-11-16 |
| `make-tests-fast-by-construction` (`testing/FR-1098` to `FR-1103`, `verification/FR-1150`) | reference | it owns making modules async and the time ratchet; `testing/FR-1245` only ranks |
| `queue-heavy-runs-and-wait-on-them-by-id`, `take-heavy-run-turns-across-a-hosts-products` | reference | heavy-run seats across a host; this change schedules inside one run |
| ExUnit `--partitions`, `--max-cases`; Ecto's partition database names | adopt | the partition pool of D3 hands out the numbers ExUnit and the test kit already honour |

No new dependency.

## Risks / Trade-offs

- [More partitions open more test databases and connections] → the database
  bound of `testing/FR-901` stays an admission bound in D1; the test kit
  creates partition databases on first use (task 2.1 checks).
- [Admitting on a spike of idle CPU overshoots when the spike ends] → the
  settle window counts each new lane as a core for 30 s, and the memory
  check is unchanged; the headroom is a setting.
- [A prepush on a host saturated by other work times out on load, not code]
  (seen 2026-11-14: prepush `1e2fdedf` failed twice at a load of 170 to 190
  on the loop host, a 60 s property timeout stuck in a database read, then a
  2 s browser navigation timeout followed by a connection ownership error) →
  inside the run D1 admits no lane past a busy reading (`testing/FR-1242/S2`),
  so the run adds no load of its own beyond its first lane. Admission cannot
  win CPU back from processes outside the run: the run's share is the
  prepush slice's weight (`give-the-main-proof-priority-on-a-loop-host`), and
  holding new agent turns while a prepush runs is the loop's admission, not
  this change's. Both stay open for a change of their own.
- [Memory per lane is a fallback 2 GB where no `unit:lane` baseline row
  exists, so the slice's 14G caps at about six lanes] → sync-heavy lanes
  then stay the bound; task 7.1 measures a lane's peak on the host and the
  baseline row is recorded, and `testing/FR-1245` names the sync work.
- [The 857 s serial file bounds any run at 857 s] → it shows as the step's
  longest item in the bound of `testing/FR-1243` and the top row of the
  serial report; splitting it is `make-tests-fast-by-construction`'s.
- [A precommit on the host runs against the host's toolchain] → the host
  converges the same pins (`services.env`, `mise.toml`); a pass is imported
  only by tree (`testing/FR-1111`), and `GATEHOUSE_LOCAL_ONLY=1` opts out.
- [The workstation's bundle needs a base the mirror holds] → D8 picks the
  newest such commit by `git ls-remote`; with none the run stays local.

## Migration Plan

Each group lands alone behind its own scenarios. D1 and D2 change only how
many lanes start; `GATEHOUSE_TEST_LANES` still pins a count and restores
today's behaviour. D3 replaces the chain; `GATEHOUSE_KEEP_GOING` and rank
order are unchanged. The precommit seat is off until `.gatehouse.exs` names
a host and the role has converged `deployment/FR-370`. Rollback is a revert
per group.

## Open Questions

Each target below is a default in `.gatehouse.exs`; changing one changes no
spec, approach or task.

1. **CPU over wall target for a prepush step whose queued work exceeds the
   idle cores (`testing/FR-1242`).** Recommendation: **6 cores** median on
   the 16-core loop host, from today's 1.7. Six is what the slice's 14 GiB
   admits at 2 GB a lane with sync lanes near one core each; raise it once
   task 7.1 measures a lane's real peak. Also: idle-while-queued below 10%
   of the step's wall time with the headroom of 2.
2. **Wall factor (`testing/FR-1243`).** Recommendation: **1.25** over the
   larger of total over mean admitted lanes and the longest item. List
   scheduling longest first is within 4/3 of the best on equal machines;
   1.25 leaves room for the rank order and start costs while still flagging
   today's runs, which are several times over.
   Decided 2026-11-13 by the orchestrator: 1.25. A project overrides it
   with `targets: [wall_factor: ...]` in its tests settings.
3. **Prediction factor (`testing/FR-1244`).** Recommendation: **2**, with a
   target of 80% of lanes within it over 7 days. Today's miss is about 15x.
4. **Serial report size (`testing/FR-1245`).** Recommendation: 25 rows in
   the report (as `mix gatehouse.durations` prints today) and 5 in the step.
   Decided 2026-11-13 by the orchestrator: 25 / 5
5. **Nightly tiers target (`testing/FR-1246`).** Recommendation: the tier
   part of the nightly at **3 cores or more** CPU over wall with containers
   counted, and under **30 minutes** wall, from 47 minutes for the whole
   nightly today. Task 5.2 measures the tier part alone first.
6. **Containers against the slice's room (D7).** Count their declared memory
   against `prepush.slice` (recommended) or move them into the slice with
   the engine's cgroup parent. Counting needs no role change and keeps the
   engine's scopes as they are.
7. **Offload trigger (`testing/FR-1247`).** Recommendation: a local slot
   wait of **60 s**, or a one-minute load above the core count, and a host
   floor of **4** idle cores with **2** lane-gate seats. Metric: the p90
   wait of a lane's `mix precommit` for a gate slot under **2 minutes**
   while the host had idle cores, from 12-25 minutes today.
   Decided 2026-11-13 by the orchestrator: as recommended. Offload once the
   local slot wait passes 60 s or the one-minute load exceeds the core
   count; the host's floor is 4 free cores and it holds 2 lane-gate seats;
   the metric is the p90 local slot wait under 2 minutes.
