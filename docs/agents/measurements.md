# Measurements

The newest record behind each rule in the other pages, one line each, so a
reader who wants the rule reads the rule first. Full records, and every
record older than the current month, are in
[`docs/measurements/2026.md`](../measurements/2026.md) under the same
headings, or in the change a pointer names.

A product's own suite figures live in that product's copy of this page.

## From [`testing.md`](testing.md)

### Package suites under load ("Tiers", `:benchmark`; `testing/FR-1025`)

MEASURED 2026-11-05: 20 runs green. Record: `keep-the-package-suites-honest`.

### Gate steps and the Rust question (`testing/FR-1055`)

MEASURED 2026-11-05: no step pays to rewrite. Record: `scan-the-repository-once-per-gate-run`.

### A no-op root compile (`testing/FR-1053`)

MEASURED 2026-11-05: 9.26 s to 1.71 s. Record: `keep-a-no-op-compile-from-rewriting-the-build`.

### The boundary step without forced compiles (`testing/FR-1054`)

MEASURED 2026-11-06: 235 s to 73 s. Record: `check-boundaries-without-recompiling-every-package`.

### The package surface scan from cached facts (`testing/FR-1052`)

MEASURED 2026-11-05: 12.8 s to 2.9 s. Record: `cache-the-package-surface-scan-by-content`.

### Disk floors and lane footprint (`testing/FR-1057`)

MEASURED 2026-11-06: a `_build` 470 MiB. Record: `keep-lanes-from-filling-the-disk`.

### A hand-back from parked builds ([`testing-runs.md`](testing-runs.md))

MEASURED 2026-11-13: 401 s, then 253 s. Record: `prepare-a-worktree-once-per-lock` 4.1.

### The loop package's suite ([`testing-runs.md`](testing-runs.md), "What bounds a hung test")

MEASURED 2026-11-14: no default timeout needed. Record: `2026.md`.

### Test closures and the affected selection (`testing/FR-001`, `testing/FR-1296`)

MEASURED 2026-11-16: 156 tests, not 1612. Record: `select-tests-by-the-functions-they-reach`.

### What a test lane leaves running (`testing/FR-1522`)

MEASURED 2026-11-24: two `sh` tick loops of a test port, 3 and 4 days old,
each its own session leader. Record: `end-what-a-test-lane-leaves-running`,
design.md, Evidence.

## From [`gates.md`](gates.md)

### A step's peak (`verification/FR-905`)

MEASURED 2026-11-17: 21 MB in each of 3 runs. Record: `2026.md`.

## From the commit gate (`testing/FR-1033`)

### What stays in front of a commit

MEASURED 2026-11-05: 30 to 37 s a hook. Record: `2026.md`.

### The formatting hook (`verification/FR-1101`, "Commit" in [`gates.md`](gates.md))

MEASURED 2026-11-15: 1.83 s a file. Record: `2026.md`.

## From the change brief (`testing/FR-1036`)

MEASURED 2026-11-06: 0.5 to 17 KB a change. Record: `2026.md`.

## From the coding loop design (`run-a-change-through-a-coding-loop`)

### Fresh-session ramp-up ("why batch tasks")

MEASURED 2026-11-06: 11 minutes to an edit. Record: `2026.md`.

### The agent CLI's real turns (task 2.7)

MEASURED 2026-11-06, Claude Code 2.1.280: `record.sh` 33 s, the CLI tier tests 27 s. Record: `2026.md`.

## From converge-a-loop-host-in-one-command (task 8.1)

MEASURED 2026-11-07, Ubuntu 24.04 dev server, Docker, Molecule in a systemd container, warm Hex cache and image: `loop_host` 406 s wall (403.4 s test), `loop_host_adopt` 158 s (156.3 s), `sandbox_databases` 112 s, and `kernel_only`, `products` and `names` together 419 s. The kernel-bound steps of `loop_host` are gated off in a container (`lagrange_kernel_apply`), so its wall excludes AppArmor and the rootless engines.

## From the load flakes (`name-the-load-flakes-and-fix-them-at-their-causes`)

MEASURED 2026-11-06, 14 shared schedulers, `mix gatehouse.flake --repeat 20` (`testing/FR-1047`): heavy run S5 (task 3.1, 19 of 20) and the archive index property (SCR-005) reproduced, then 20 of 20 after their fixes; the per-run `:tmp_dir` (task 3.6) 20 of 20 in two side-by-side copies; H1, H3 to H8 not reproduced on the base. Records: `2026.md`.

## From the loop host's lost cluster (`keep-the-live-cluster`)

MEASURED 2026-11-13 on the loop host: a minor PostgreSQL pin bump (18.6 to 18.7) ran the `databases` role's `pg_dropcluster --stop 18 main` on the live named cluster `main`, losing the loop and staging databases with no dump to restore; the turn limit fell back to 11 and was set to 32 by hand. Record: `keep-the-live-cluster` design, "Context".
## From the host prepush verdicts (`derive-gate-records-on-the-proven-tree`, `attribute-repeat-failures-to-the-base`, `budget-host-resources-at-converge`)

MEASURED 2026-11-13 on the loop host, `~/loops/logs/prepush-*.exit` and `.log`: 98 host prepushes, 29 green and 67 red (30% green); about 27 reds on `loop.rehearsal` (a record of an older lib tree) and 17 on `package_surface` (stale `surface.baseline` rows from `main`), 25 to 90 minutes of host time each; 5 hand-backs that day proved a `package_repeat` failure in an untouched file was a base flake by hand. Records: the three changes' proposals.
## From the 2026-11-14 landing (`import-a-pass-from-its-seat-and-find-the-agent-cli`, `rehearse-each-loop-tree-once`)

MEASURED 2026-11-14 on the loop host, land/1114M: `mix gatehouse.passed.import prepush SHA --from TARGET:PATH` failed twice because the run took seat 2 and the seat is only in `prepush-<sha8>.seat`; the prepush `loop.rehearsal` step named 101 changes (`pending/2`) while `stale/1` gave 29; 90 of 101 rehearsals run as parallel `mix` processes failed on a shared scratch name and the `_build` protocol race, and sequential reruns converged; a rehearsal over non-interactive ssh found no `claude`, which lives in `~/.local/bin`. Records: the first change's proposal and `rehearse-each-loop-tree-once/scr/001`.

## From the loop host's inbox (`keep-the-inbox-to-decisions`)

MEASURED 2026-11-14 on the loop host: `mix lagrange.loop inbox` printed 1.5 MB; 206 `wait` items made 738 KB (median 263 B, max 92,678 B), each naming the whole `depends_on` chain; 228 untabbed lines of `openspec validate` output leaked in; 76 asks covered 25 changes; 47 asks shared one overflow cause; `--json` printed text. Records: the change's proposal.

## From the loop host idle behind asks (`notice-a-loop-host-idle-behind-asks`)

MEASURED 2026-11-14 on the loop host: for hours a load average of about 5 on 16 cores while every prioritized change was parked on an ask, 47 of the asks overflow asks with one cause; no stall item opened (a few loops stayed live) and no idle-red alarm fired. Records: the change's proposal.
## From the RESHER mutation prepush (`run-mutation-testing-on-demand-and-weekly`)

MEASURED 2026-11-14 in RESHER (owner's report): a `prepush` with the `mutants.check` step over `muex` ran 10 h 22 min, 2430 mutant runs over 31 files, did not finish and was cancelled as a blocker. Record: the change's proposal and design Measurements.

MEASURED 2026-11-14 in RESHER (orchestrator's report): a `mix gatehouse.mutate --function Resher.Clock.travel/2` smoke took 305 s, mostly constant overhead (boot, compile, the closure's baseline) rather than mutant runs. Record: the change's design D11, D12 and Measurements.

## From mechanism members in RESHER contracts (`derive-mechanism-members-in-contracts`)

MEASURED 2026-11-14 in RESHER `land-1114i`, 115 open and archived `contract.yaml` files (68,197 lines, 1,454 resource entries): 542 lines list a mechanism member (`archive`, `archived`, `unarchive`, `restore_version`, `custom_values`, `contact_info`, `attachments`) and 140 comment lines explain them; 622 entries declare `archival: true` and 133 list `archive`; 2,543 lines list `id`, `inserted_at` or `updated_at`. In Axonn, 52 `tenant_id` lines beside 286 `multitenancy` lines. Records: the change's design, Evidence.

## From one task's share of a change (`brief-a-lane-from-one-task`)

MEASURED 2026-11-14 with `wc -c` at `0a76b40c5`: `verify-and-sync-a-products-richer-ash-contract` holds 34,988 bytes of artifacts; task 3.1 with the requirement and decision it cites is 3,463 bytes (9.9%), task 5.1 with its citations 2,693 bytes (7.7%). RESHER change 10 holds 200,957 bytes for 29 tasks. Records: the change's design, Evidence.

## From the RESHER loop host's silent holds (`hold-work-only-for-its-own-cause-and-say-so`)

MEASURED 2026-11-14 on the RESHER loop host (orchestrator's report): change 09 on `main` with every task ticked and no archive held 10, 11 and 12 for hours; the breaker held the streams `core` and `V` on parks caused by a missing 1C stand and unlanded dependencies; `pause --unprioritized` placed at a load of 133 stayed for hours at a load of 7 on 16 cores; change 91 group 9 took about 17 CPU hours on tasks that need a live external system, and 34 more changes hold `--stand` or `--record` tasks. MEASURED 2026-11-14 in this repository at `15fa393ef` by reading `packages/lagrange_loop/lib`: seven code paths place a hold, two of them (`Spend`, `VerdictReact`) open an inbox item and one (`LimitHold`) lifts by itself; `StreamCost.judge/3` counts every non-`closed` event of the window as a park; no watch rule archives a landed change. Records: the change's design, Evidence.

## From two prepushes of one branch (`run-one-prepush-per-branch-and-reattach-its-wait`)

MEASURED 2026-11-14 on the RESHER loop host (orchestrator's report): two prepushes of one branch ran at once, and a caller that lost its session could not find its run. MEASURED 2026-11-14 in this repository at `9b27016` by reading `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush` (267 lines): a start supersedes only active units whose sha is an ancestor; the queue path and the admitted path each `rm -f` the log and exit file of the same short sha without checking for a live run; `PREPUSH_LOGS` is one directory per account and no run file names the repository; `mix gatehouse.heavy` has no cancel or per-id status. Records: the change's design, Evidence.

## From a 15-minute host prepush (`spend-the-prepush-on-what-changed`)

MEASURED 2026-11-14 on the loop host (coordinator's reading of `prepush-0a76b40c.log`, 15 minutes of wall time, against `prepush-land3-eb06d70c3.log`): `boundary.packages` 604 s against 79 s, `sobelow` 347 s against 93 s, `deps.audit` 102 s against 9 s, and in the first run `packages compile alone` 383 s, `gettext` 201 s, `openspec.check` 187 s and the affected tests 186 s, bounded by `loop_host_prepush_test` (87 s) and `loop_host_checkouts_test` (69 s); the budget line showed the host CPU-bound. MEASURED 2026-11-14 in this repository at `3cefcaf`: `lagrange_kernel` holds 62 sync test files against its `sync 29` row, whose change `run-the-serial-tests-async` exists in no change or archive directory; `loop_host_prepush_test.exs` holds 672 lines, 31 tests and 16 `describe` blocks, `loop_host_checkouts_test.exs` 545 lines, 22 tests and 13 blocks; the prepush runs `openspec.check --all`; `lagrange-prepush` reads no load. Records: the change's design, Evidence.

## From the tree tests that stalled the loop (`Gatehouse.SourceRules.listed/3`)

MEASURED 2026-11-15 on the owner's laptop, load 8 to 12: one listing of the checkout 507 ms to 171 ms, twenty at once 5,150 ms to 1,380 ms; the three tree tests in `ops/test/gates/group_kill_test.exs` and `local_play_test.exs` 2.3 s to 1.0 s (median of 3). Record: `2026.md`.
## From the loop's dependency parks (`run-a-task-after-the-tasks-it-builds-on`)

MEASURED 2026-11-15 (orchestrator's report, Lagrange loop store): 125 converged runs; 67 waiting with "blocked on an undone task of the same change", 36 on overflow asks, 17 held because three runs of a change wait on one ask, 1 on "base main moved"; the stream `gates` held at an own park share of 0.4 against 0.3. RESHER loop store: 21 waiting on undone tasks, 9 on overflow, 3 held, streams `core` and `V` held at 1.0. MEASURED 2026-11-15 in this repository at `server/main` by reading `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `schedule.ex`: `run_tasks/3` checks only other changes' holds and dependencies, and `Schedule.ready/1` reads readiness among the runner's open list, which a parked task has left. Records: the change's design, Evidence.

## From the loop's overflow and base-move asks (`decide-overflows-and-base-moves-by-a-standing-setting`)

MEASURED 2026-11-15 (orchestrator's report): 36 Lagrange runs waiting on "choose continue, split or rewrite ... (no estimate of the rest)", 1 on "base main moved", 9 RESHER runs on overflow. MEASURED 2026-11-15 in this repository at `server/main` by reading `runner.ex` and `config.ex`: `overflowed/7` parks both `split` and `choose`, `BaseRule.attempt/4` is the only path that resolves a conflict before a task's turn, and `Config` holds no setting for either decision. Records: the change's design, Evidence.

## From three RESHER lane tooling defects (`fix-three-product-lane-tooling-defects-found-on-1115`)

MEASURED 2026-11-15 (orchestrator's report, RESHER lanes): a task commit of a Russian task text was refused by RESHER's commit-msg hook; `mix gatehouse.handback` failed in preflight with "assets/node_modules is missing" on a lane that held it; a loop started from an orchestrator session ran the agent CLI with that session's `CLAUDE_CONFIG_DIR`. MEASURED 2026-11-15 in this repository at `server/main` by reading `task_commit.ex`, `handback.ex` and `accounts.ex`. Records: the change's design, Evidence.
## From tool calls spent on waiting and rereading (`fewer-tool-calls`)

MEASURED 2026-11-15 on loop host dev1, transcripts of the last 2 days (265 loop sessions, 4515 tool calls): 315 background commands were "stopped after reaching its background time limit" (the harness backgrounds a long command and kills it when its Bash `timeout` runs out, default 120000 ms; mostly `mix test` and `mix precommit` started without a timeout, then rerun); 14.5% of calls were waiting (sleep or until-loops in Bash, Monitor, TaskStop), typically Bash auto-backgrounded, then a Monitor until-loop on its output file, then TaskStop, although headless loop sessions receive `<task-notification>` completion notices (1158 seen); 127 extra `sed -n` slices of a file already sliced in the same session; 457 single read-only calls followed by another single read-only call. The lane protocol skill gave two opposite wait rules, one against a Monitor and one for a Monitor until-loop. Records: the commit messages of lane `fewer-tool-calls`.

## From the server proof's red runs and plan (`bound-the-prepush-plan-and-stop-it-at-the-first-red`)

MEASURED 2026-11-16 on loop host dev1 (16 cpus), logs `~/loops/logs/prepush-<sha8>.log` of six Lagrange proofs: `affected` ran 1180-4586 s in four red runs and 77-278 s in two green ones, and the first red lane ended at 250-553 s in each red run; reruns alone after all lanes took 132-2505 s; `e0c8f1dd` cut 183 items (113 single files of `lagrange_model_access`, 21 of `ops` rank 3) and predicted 1577538 s, `ops-r3-1of21` at 397999 s against 410 s run, about 20 items naming no file each ran the whole `lagrange_model_access` suite (103-173 s); CPU over wall 3.8-5.5 cores, 242-1699 s of idle cores beside waiting lanes; `sobelow` 192-795 s and `packages compile alone` 206-428 s per proof. MEASURED 2026-11-16 (orchestrator's report, prepush `939c62e1` on dev1, 71 min): `affected` 3307 s at 2.8 cores over wall and 1.6 lanes on average, 1855 s of idle cores beside waiting lanes; 97 items predicted at 77035 s, the longest `lagrange_engine` as one item of about 190 files at 41404 s. Records: the change's design, Evidence.
## From waiting inside a coder turn (`stop-waiting-inside-a-coder-turn`)

MEASURED 2026-11-16 on loop host dev1 over the 40 newest coder transcripts, deduplicated by message id: 79% of turn wall time was tool wait (30.9 h against 8.0 h of model time); `mix precommit` inside the turn held 4.9 h in 24 calls although the runner runs the gate after the turn; polling loops held about 6 h (108 Bash and 36 Monitor calls with an until, for or sleep loop); 1.06 tool calls per tool-using message; 82k cache-read tokens per message. Of 122 queued `<task-notification>` notices, 91 reached the model as an attachment of its next tool round and 31 did not reach it; 7 foreground calls were backgrounded at their timeout (`timedOutAfterMs`). Records: the change's proposal and design.

## From a gate's idle cores (`spend-a-gates-wall-time-on-its-idle-cores`)

MEASURED 2026-11-15 by the orchestrator, prepush of `aaee19ef` on loop host dev1: 2601 s of wall against a bound of 1157 s, 3.5 cores busy on average, 1744 s of idle cores beside waiting lanes. This is the base task 7.1 compares three prepushes of the change against. Records: the change's design, Measurements.

MEASURED 2026-11-17 on loop host dev1, `LAGRANGE_TOPOLOGY_CONTAINER=1 mix test.tiers` in the `--nightly` `lagrange-prepush` units (task 5.2): on the base (`bb645fdc`) about 3,970 s of wall, 0.8 cores CPU over wall without the containers, 4 items at once (one per directory); on the head with the scenario items (`7ae68a9f`) about 5,950 s of wall including alone reruns of two red items, 1.2 cores with containers counted (5,590 s of container CPU), most items at once 3 of 10, held by the Docker turns, 4,047 s of idle cores beside waiting lanes. Records: the change's design, Measurements.

## From shards that consolidate one build (`build-one-checkout-safely-from-parallel-commands`, SCR-001)

MEASURED 2026-11-15 (orchestrator's report, dev1 prepush `a0e60572`, first attempt): at 19:38 to 19:39 shards `ops-r4-10of15` and `ops-r5-1of5` of the `affected` step failed together; one with "Error loading module 'Elixir.Enumerable'" and `Req.Finch` failing to start, the other with `File.Error` "could not write to file .../ops/_build/test/lib/lagrange_ops/consolidated/Elixir.Reactor.Argument.Build.beam: no such file or directory". Its log `~/loops/logs/prepush-a0e60572.log` now holds the green rerun of 19:44. MEASURED 2026-11-15 by reading `~/loops/logs/prepush-51fae451.log` on dev1 (2026-11-14): 6 `File.Error` lines under the same `ops/_build/test/lib/lagrange_ops/consolidated/`, raised from `Mix.Compilers.Protocol.consolidate_each/4`, failing shard `ops-rlast-24of68`. Records: the change's proposal, Why, and SCR-001, Evidence.

MEASURED 2026-11-16 by reading `~/loops/logs/prepush-59633cbc.log` and `/tmp/gl-3412132-58178/gatehouse-r1.log` on dev1: with the lanes run under `--no-compile`, slice `gatehouse-r1` failed 51 of 262 tests, 48 failure lines naming a gatehouse module "not available" after `Gatehouse.ReportedEdgeTest` ran an in-process `Mix.Task.run("compile")` from its fixture directory; `packages/gatehouse/_build/test/lib/gatehouse/ebin` kept its 22:06:09 directory time and the failing modules' beams their older times, so no process rewrote the build. 0 of the 39 other prepush logs on dev1 from 2026-11-15 hold that error, and none ran lanes with `--no-compile`. MEASURED 2026-11-16 on the Mac seat: a probe test under `mix test --no-compile` that runs `Mix.Task.run("compile")` inside `File.cd!/2` went from 33 `_build/test` code paths to 0; under plain `mix test` and under `--no-deps-check` the call returned `:noop` and kept 33. The same `gatehouse-r1` files beside `gatehouse-r0`, seed 739623, under `--no-deps-check`: 262 of 262 and 9 of 9 passed. Records: the change's design, D3.

## From the dependency chains the loop waits behind (`wait-less-on-dependency-chains`)

MEASURED 2026-11-16 at `server/main` `5169f4fe9` over the open changes' metadata, tasks and deltas: 148 of 293 open changes wait on an open dependency; the longest chain has 18 links; 16 changes have every task ticked and are not archived; 104 of 335 open edges cite no requirement id of the dependency, 53 of them not named in the proposal either; read as met once cited work landed and with those 53 edges dropped, 101 would wait and the longest chain would have 16 links. Record: `2026.md`; the change's design, Evidence.

MEASURED 2026-11-16 at `lane/wait-chains` `70074652e` with `mix gatehouse.openspec.roadmap --chains`: under the met rule 101 of 294 open changes wait (34%), the longest chain has 16 links from `spend-the-prepush-on-what-changed` to `drive-a-loop-from-a-chat-within-limits`, and 16 have every task ticked and are not archived; with `--rule archived` 138 wait (47%) and the longest chain has 18 links. The two ceilings were set to 34 and 16. Record: `2026.md`.

MEASURED 2026-11-16 on the developer Mac at tree `740ffeb91` (task 4.3, second sample): 20 test files from 10 packages, each run alone under `GATEHOUSE_CLOSURE=node`; every repository module a file loads beyond its app's empty run is in the file's node closure (0 outside in all 20). Records: `select-tests-by-the-functions-they-reach` design.md, Decision 9.

## From the step key (`cache-a-step-pass-by-its-inputs`, `testing/FR-1186`)

MEASURED 2026-11-17 on the developer Mac, load 28 to 45 on 14 CPUs, at `0d39110c0`: the 18 keyed prepush steps through `run_with_ledger/3` took 208.4 s in a first land tree and 1.9 s in a second land tree of the same commit plus a README-only merge, all 18 skipped on their key; keying all 18 takes 887 ms warm (median of 5). Under the compiled-md5 build the second tree hit 0 of 18 (317.4 s), so a check is keyed by its source. Record: `cache-a-step-pass-by-its-inputs` tasks.md, task 3.1.
MEASURED 2026-11-17 on the developer Mac (14 schedulers, load average 40 to 52), 1674 test files, three rounds: node keys (`Closure.keys_in/2` under `GATEHOUSE_CLOSURE=node`) 41.3 s before each node's key entry was built once for all tests, 12.8 to 18.6 s after, 7.6 to 9.0 s (load average 53 to 109) once each key task got the graph without its parsed sources, the keys unchanged; module keys 1.1 to 1.4 s; node build plus every closure 0.85 to 1.77 times `Closure.build/1`, too noisy for task 1.3. Records: `select-tests-by-the-functions-they-reach` design.md, Decision 7.

MEASURED 2026-11-17 on the developer Mac, the lane's `packages/gatehouse` over tree `baf90dae`, `aaee19ef` to `baf90dae` (task 5.1): node mode selects 296 of 1612 test files, module mode 1612; own reach p50 311 files (target under 150), full closure p50 1122 (891 without the globals). With `use Boundary` not driving its module (experiment, SCR-005) 175 and p50 251. Records: `select-tests-by-the-functions-they-reach` design.md, Decision 8.

MEASURED 2026-11-17 on the developer Mac (14 CPUs, `GATEHOUSE_GATE_SLOTS=3`, default closure mode), landing train `land/1117a`: `mise exec -- mix prepush` took 3626 s on `97428d45a` (red in sobelow and affected), then 786 s green on `8801678b5` with 15 steps passed earlier on their key, and 777 s green on `e79c7d073` with 11. The dev1 prepush of `land/1116a` `b0216ad87` took 111 min. Records: `prepush` step tables of the runs, the `land/1117a` hand-back.
## From the gate speed drafts (`gate-speed-2`)

MEASURED 2026-11-16 on the developer Mac (14 cores, 36 GiB RAM, about 9.2 GiB free), lane worktree at `d90b69eac`, `GATEHOUSE_LOCAL_ONLY=1 /usr/bin/time -l mix precommit --all`, three runs, the process tree's summed RSS sampled every 2 s: tree peak median 1.78 GiB (1.93, 1.49, 1.78), largest single process median 1.45 GiB, wall 547.2 s cold and 88.7 s and 95.2 s warm; the 6 GiB slot reservation gives 1 slot. Record: `size-local-gate-slots-by-measured-peak` design, Evidence.

MEASURED 2026-11-16 over 255 dev1 prepush logs: about 22 runs failed a step that took under 60 s (`loop.rehearsal` in 17) and still ran `affected`, about 38,000 s of it in all. Record: `stop-a-prepush-at-its-first-cheap-red` design, Evidence.

MEASURED 2026-11-16 at `server/main` `d90b69eac`, first-parent since 2026-11-01: the `packages/lagrange_loop/lib` tree moved 95 times and the tree of the accounting files of `coding-loop/FR-246` 58 times; 167 open changes carry a `rehearsal.txt`. Record: `derive-gate-records-on-the-proven-tree` SCR-002.

MEASURED 2026-11-16 over 257 dev1 prepush logs in `~/loops/logs` (2026-11-14 to 2026-11-16): 1 run (a76f139a, `land/1116b`) ended with the `testing/FR-1234` refusal, after 2,456 s of host-seat waiting and no failed fetch; two more logs (e406606a, 56b263fe) hold the refusal text only inside failing `affected` test output. Record: `refresh-a-queued-prepush-on-a-moved-main` design, Evidence.
MEASURED 2026-12-17 over the 103 dev1 prepush logs `~/loops/logs` keeps (2026-12-03 to 2026-12-17; 61 of them 2026-12-10 to 2026-12-16), with `grep -l "prepush refused before its first step"` and `grep "^refresh: \|base moved to .*refreshed"` and the `prepush-*.refreshed`/`.stale` files: 0 runs of a branch other than `main` ended with the `testing/FR-1234` refusal (oracle 0 met). 2 `main` runs did (0b943ef4, 74c5e3a5, both 2026-12-06, after 792 s and a seat wait behind two prepush runs); the refresh covers branches only (design D3). 0 runs were refreshed, so there are no refresh waits; 1 unit merge at checkout (1074165b, RESHER `deps/refresh-2026-12-13`) conflicted in `mix.lock` and failed as designed. Only 3 of the 103 logs are branch runs (lagrange 1, RESHER 2), so the week holds few chances for a refresh. Task 5.1 of `refresh-a-queued-prepush-on-a-moved-main`.
MEASURED 2026-11-17 on the developer Mac (load average 31 to 34), the lane's `packages/gatehouse` after SCR-005 (on `240cbca6b`) over tree `baf90dae` with `inert_uses: ["Boundary"]`, `aaee19ef` to `baf90dae` (task 1.5): node mode selects 175 of 1612 test files (target under 200), module mode 1612; own reach p10 3, p50 251, p90 906, max 1765; full closure p50 1116 (885 without the globals); node graph build 9.6 s. Records: `select-tests-by-the-functions-they-reach` design.md, Decision 8.
MEASURED 2026-11-17 on the developer Mac (load average 33 to 42), `lane/canary-after-landing` at `ed1b2ac26`: the blocking `example` build in `mix prepush` (`Ops.Canary.report/2` through `mix run`, boot included) took 111 s with `tmp/canary` removed and 24 s warm; both under the 120 s bar. Record: `run-the-product-canary-after-the-landing` task 1.1.

## From the warm worktree build (`warm-a-worktrees-build-from-a-sibling`, `testing/FR-1327`)

MEASURED 2026-11-17 on the developer Mac at the lane tree on base `76cb64beb`: `Gatehouse.OpenSpec.Warm.check/1` over this repository's `deps/` and `_build/` (dev, test) took 112 ms, 85 ms and 80 ms in three calls of one `mix run`, and found nothing on a warm tree; it starts no `mix`. Task 1.1 of the change.
MEASURED 2026-11-17 on dev1 from `~/loops/logs/prepush-beb2fd49.*` and the prepush clones' `gate_run` events: the 113 s RESHER prepush `beb2fd49` of 2026-11-16 took its product seat in 1 ms and waited about 40.5 minutes for a host seat held by two Lagrange prepush runs; RESHER's other prepush runs that day took 542 to 4,816 s and no dev1 prepush has a queue ticket (`PREPUSH_QUEUE` empty). Record: `let-a-short-proof-pass-a-long-one` design.md, Evidence, and its SCR-001.
MEASURED 2026-11-17 on the developer Mac under `mise exec --` (load average 14 to 30 at the start, 51 at the end, 6 h 46 min), tree `bfec96e3c` (task 4.1): `GATEHOUSE_CLOSURE=node mix gatehouse.reach.replay --count 20 --seed 20261116`, 18 faults compiled, 11 misses: 2 a defect of the replay's selection for a global file, 1 a Mix task named by a string, 8 that passed a second run under the same fault at load 17 to 39. Records: `select-tests-by-the-functions-they-reach` design.md, Decision 9.

MEASURED 2026-12-30 on the developer Mac, tree `1f81781777` (task 4.1): `mix gatehouse.reach.replay --count 40 --seed 20261230 --minutes 22 --timeout 240000`, 39 faults, no miss, 27.5 min. A change of one function selects 1,263 of 3,273 test files (median 1,005) by function against 1,911 (3,273) by module, once each test file has a record. RESHER `4d696a4339`: 3,768 of 4,233 (4,233) against 3,074 (3,740), so it keeps the module mode. Record: Decision 9 of `select-tests-by-the-functions-they-reach`.
MEASURED 2026-11-17 on the developer Mac (load average 36 to 38): the removal check's fetches of the two git products (`testing/FR-1043`) take 24.1 s with cold clones (both `git clone --no-checkout` in parallel) and, warm, 3.3 s for Axonn and 1.2 s for Reelsberry (`git fetch origin main`); the longer governs, so 24.1 s cold and 3.3 s warm, paid only when a pushed range removes a package. Record: `run-the-product-canary-after-the-landing` task 1.3.
MEASURED 2026-11-17 on the developer Mac (14 cores, load average 45 to 96), train `land/1117e`: the prepush step `worktree_check` failed its 1 s wall-clock budget at 5389 ms and, after the check lost its full `priv/` glob, at 1709 ms; standalone runs took 1222 to 1566 ms or passed. Each file call took 1 to 2 ms at that load, and parallel listing was no faster (694 to 1142 ms sequential, 1017 to 1538 ms with 32 tasks). `:erlang.statistics(:runtime)` around `Warm.check/1` read 28 to 29 ms of CPU for 235 to 253 ms wall at load 45 to 77. Record: `run-the-worktree-check-first-and-warm-new-lanes` SCR-001 and design D2.

## From the openspec check budget (`check-the-openspec-tree-in-thirty-seconds`, `gates/FR-028`)

MEASURED 2026-11-17 on the developer Mac (14 CPUs), `time mix openspec.check --all` on the lane tree cut from `223de52c0`: base 110.6 s at load 54 to 72; after the change, at most 2 steps side by side, 18.1 s at load 31 to 30 with no `budget:` line, 38.1 s at load 67 and 64.9 s (run 35.4 s) at load 65 to 102, where scenario links and spec refs pass their 5 s budget. With the file lists from git, 82.9 s (run 34.0 s, scenario links 11.6 s) at load 91 to 79. Record: `check-the-openspec-tree-in-thirty-seconds` design.md, Evidence.

## Commit gate (`make-the-commit-the-gate`)

MEASURED 2026-11-17 on the developer Mac (14 CPUs), worktree at `f2e65fb70` before any code change of the lane (task 1.1), `GATEHOUSE_ACTOR=agent GATEHOUSE_LOCAL_ONLY=1`, three runs per case in order edit, again, tick. Method: "commit" is what a commit costs the lane today, the PreToolUse guards (`mix gatehouse.step readonly`, `mix gatehouse.step test_integrity`) plus the background `mix gatehouse.run precommit --json` until its verdict lands, on an uncommitted edit; "again" is `mix gatehouse.run precommit --json` with nothing changed since the previous run. Seconds, with the 5-minute load average at the start:

| Case | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| one-line edit in `packages/gatehouse/lib` | 828.2 s (load 48.8, red: `pubsub_check` timed out) | 269.3 s (load 40.7) | 504.3 s (load 32.6) |
| `tasks.md` tick only | 99.6 s (load 51.5) | 63.5 s (load 33.4) | 129.9 s (load 137.7) |
| `mix precommit` again, nothing changed | 95.4 s (load 45.5) | 5.3 s (load 33.6) | 20.1 s (load 157.4) |

After, MEASURED 2026-11-17 on the same Mac, lane worktree with every code change of the lane in place (task 5.3), after a green `mix precommit` dry run, `MIX_ENV=test GATEHOUSE_ACTOR=agent GATEHOUSE_LOCAL_ONLY=1`, three runs per case in order edit, again, tick. Method: "commit" is what the `pre-commit` hook now runs, `mix gatehouse.run precommit --tree <tree>` in place on the tree a temporary index writes after `git add -A`; the edit is a blank line and a comment appended to `packages/gatehouse/lib/gatehouse/result.ex`; "again" is the same call on the same tree; "tick" is the edit undone and one `tasks.md` box ticked. Seconds, with the 5-minute load average at the start:

| Case | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| one-line edit in `packages/gatehouse/lib` | 585.7 s (load 66.2) | 495.4 s (load 78.9, red: `pubsub_check` timed out, `registries` over its memory baseline) | 691.2 s (load 55.7, red: `pubsub_check` timed out) |
| `tasks.md` tick only | 228.1 s (load 74.7) | 101.0 s (load 58.5) | 72.6 s (load 72.8) |
| `mix precommit` again, nothing changed | 31.6 s (load 73.6) | 10.6 s (load 60.2, the red verdict stands) | 8.6 s (load 74.0, the red verdict stands) |

Reading: the load was 1.5 to 2 times the before runs, so the edit case shows no gain; its cost is the steps the diff reaches, which the cache does not shorten by design. "Again" decides on the recorded verdict in one boot. A tick still runs every step that declares no `paths:` (`text`, `prompt_names`, `task_ledger`, `quarantine`, `gate_answers`, `boundary.packages`, `sobelow`, `dead_paths`), since such a step keys on the whole tree (design D2); about ten keyed steps report `cached`, and `compile` does not rebuild. Declaring `paths:` on those steps is the follow-on that makes the tick case cheap. The before "commit" also left the lane waiting for a background verdict; the after commit holds its verdict when it returns.
## From the walk and read budget (`walk-no-disk-for-what-git-lists`, `verification/FR-903`, `verification/FR-1308`)

MEASURED 2026-11-17 on the developer Mac, one-minute load 25 to 36: `mix openspec.check --all` warm and unchanged, `scenario links` 10.7 s, 5.9 s, 7.4 s (totals 29.4 s, 23.0 s, 40.5 s), over the 3 s target; `mix gatehouse.step source_rules --all` 139 s then 102 s; `no_root_walk` baseline sum 44.

## From the seat routing draft (`route-heavy-runs-to-the-seat-that-finishes-first`)

MEASURED 2026-11-17 on the developer Mac (owner's report), load average 40 to 65 on 14 CPUs: prepush steps `registries`, `pubsub_check` and `package_repeat` failed after an 1800 s seat wait, and `sobelow` took 383 s against 19 s on a calm run. Record: the change's proposal, Why.

MEASURED 2026-11-17 on the developer Mac (load average 75 to 79 on 14 CPUs), lane `forward-design` (task 3.1): `mix gatehouse.openspec.related "warm slot pool"` warm over 302 open changes and the living specs took 39.5 s wall, 4.4 s user + 4.3 s sys; `mix gatehouse.step citations --all` on the same tree, same load, took 53.7 s wall, 3.3 s user + 3.1 s sys, so the command's own CPU net of the Mix boot is about 2 s (budget 3 s). Record: `answer-forward-questions-before-approval` design.md, Load and time budget.

## From the step inputs (`key-each-gate-step-on-its-own-inputs`, `gates/FR-034`)

MEASURED 2026-11-18 on the loop host (16 CPUs, 5-minute load 16 to 30), tree `56e74905a` (task 1.2). Method: two `git archive` checkouts of the tree in `/tmp`, A and B; `Gatehouse.Registries.check/1` under `Gatehouse.Capped.run(..., sample: true)` (peak by `heap`, the step's own measure) in a fresh `elixir -pa _build/test/lib/*/ebin` VM per run, with the `:cache_dir` override. "cold" is an empty cache dir; "warm" is A on the cache an earlier A run saved; "clone" is B on a copy of that warm cache, as a worktree cloning another's `_build`. "before" compiles `Gatehouse.Registries.Source` without `portable: true`, the scan keyed per root as it was before task 4.2; "after" is the tree as it is. Peak MB, with seconds:

| Case | before | after |
|---|---|---|
| cold | 27.3 (27.4 s), 27.3 (22.9 s), 36.0 (32.4 s) | 26.7 (23.8 s), 33.7 (23.9 s), 26.7 (19.9 s) |
| warm, own root | 21.4 (12.0 s), 21.4 (13.8 s), 21.4 (9.5 s) | 18.2 (9.7 s), 21.4 (10.2 s), 21.4 (12.0 s) |
| clone of a warm `_build` | 31.3 (22.7 s), 27.3 (21.0 s), 27.3 (18.8 s) | 21.4 (13.5 s), 21.4 (14.6 s), 21.4 (15.8 s) |

Reading: before the portable scan, a clone of a warm `_build` peaked and timed like the cold run, so a cloned cache served registries nothing, which confirms the cause `gates/FR-034` names; after it, the clone runs as warm. Cold peaks here are 27 to 36 MB, not the ~160 MB the gate reported against the 22 MB baseline, so the cold parse is one cause of that gate peak and this run does not account for the rest. Each run reported the same one finding, `LagrangeWebKit.MixProject` was not compiled, because it ran outside the Mix project.
MEASURED 2026-11-06: `record.sh` 33 s. Record: `2026.md`.
## From the breaker holds on dev1 (`probe-a-held-stream-and-skip-host-faults`)

MEASURED 2026-11-16 on loop host dev1 (orchestrator's report): the stream breaker held 26 changes, the Lagrange streams `gates` at an own park share of 0.4, `loop` at 0.6 and `runtime` at 0.6, and the RESHER streams `core` and `V` at 1.0; many of the parks were host faults of the night (a staging prepush that could not run for a missing browser, dirty worktrees, a lost heavy queue), and only `resume --stream` lifted a hold. MEASURED 2026-11-16 in this repository at `bb645fdc5` by reading `packages/lagrange_loop/lib`: `StreamCost.judge/3` counts every non-`closed` event of the window; `harness_fault` events carry only a `reason` text. Records: the change's design, Evidence.
## From prepush runs cancelled when main moved (`keep-a-run-whose-base-moved`)

MEASURED 2026-11-16 on dev1 (orchestrator's report, prepush verdict rows): of the last 40 prepush runs, 19 ended with exit 130 because they were cancelled as stale after another lane landed, often after 20 to 30 minutes of a run of about 50 CPU-minutes; 17 ended green and 4 red. MEASURED 2026-11-16 on dev1 (orchestrator's report, loop transcripts of 24 hours): 256 coder turns, none halted on a token wall, mean 21 minutes, p90 62 minutes. MEASURED 2026-11-16 in this repository at `origin/main` `5169f4fe` by reading `lagrange-prepush` and `Gatehouse.Tests.Store`: each seat proves in its own clone and the pass store lives under the clone's git common directory. Records: the change's proposal, Evidence.

## From the idle reference of the cheap tier (`run-a-gates-cheap-tier-first`)

MEASURED 2026-11-19 on the owner's Mac (14 cores), three `mix gatehouse.run precommit --all --json` runs of `land/1118e` at `84b099004` started at 1-minute loads 10.4, 12.3 and 9.1: 16 steps had a median at or under 15 s (`compile`, `format`, `deps.unlock`, `readonly`, `shebang_mode`, `complexity`, `doc_links`, `tree_guards` 14.7, `alias_check`, `check_comments`, `migrations.check`, `signal_listeners`, `replay_keys`, `image_packages`, `ash_codegen` 11.5, `loop.rehearsal` 15.0); `text` 47.0, `source_rules` 103.2 and `boundary.packages` 150.9 did not; `registries` peaked at 159 MB in run 1 and 21 MB in runs 2 and 3 on the same tree. Record: the change's design, Measurements.

## From the overload reruns of steps load cannot fail (`rerun-only-load-sensitive-steps-on-overload`)

MEASURED 2026-11-19 on loop host dev1 (read only, the lane gate logs of `/home/dev1/loops/_loop/gates` from 2026-11-18): 6 gate runs reran 14 overload reds (`testing/FR-1349`), all at a lane gate seat ceiling of 3, and every rerun ended with no seat under its ceiling after 10 minutes; 11 were steps that run no tests (`boundary.packages` 4, `gettext` 4, `packages compile alone`, `openspec.check`, `source_rules`) and 3 ran tests or timed work (`affected` 2, `tree_guards`); the waits ran one after another, 140 minutes in all, 110 on the 11; a prepush of `12f0055c` and a precommit of `4caca88d` waited 40 minutes each. The prepush logs of `/home/dev1/loops/logs` from 2026-11-18 held 3 overload reruns (`loop.rehearsal`, `affected` 2), each of which found a seat. MEASURED 2026-11-19 on the owner's Mac (the `gate_step` events of the Lagrange clone, 2026-11-17 and 18): 39 gate runs held 45 overload reds, 32 of steps that run no tests (`source_rules` 9, `proposal_checks` 8, `package_surface` 5, `registries` 5, `format` 4, `openspec.check`) and 13 of tests or timed work (`affected` 6, `loop.rehearsal` 6, `tree_guards`); the 26 runs with only the first kind spent at most 110 minutes in their rerun phase (each run's seconds less its longest step), 274 minutes over all 39; one `step_overload` event, `source_rules` red in 100 s at load 27.29 over 21 on the Mac and green in 7247 s on dev1. Record: the change's proposal, Why.
## From one listing per gate run (`scan-the-repository-once-per-gate-run`)

MEASURED 2026-11-19 on the owner's Mac (14 cores), `mix gatehouse.step <step> --all` on `land/1118f` at `6e7cb7d26` before and after one shared listing, with a counting `git` wrapper (24 Mix path-dependency starts included): `git` processes went from 1,472 to 237 in `source_rules`, 460 to 26 in `registries`, 104 to 26 in `dead_paths`, 455 to 164 in `package_surface` and 28 to 26 in `text`; walls went from 69.37 to 61.61 s, 22.12 to 9.74 s, 6.77 to 5.25 s, 37.85 to 16.72 s and 15.15 to 8.53 s, at 1-minute loads 8.7 to 12.8. The listing is 2 `git` processes per step; `source_rules` misses its 10 s target on CPU in the rules. Record: the change's design, Measurements.

MEASURED 2026-11-19 on the owner's Mac, `:erlang.statistics(:runtime)` around `Gatehouse.Text.findings/1` over 10,832 listed files, four calls in one VM: 1,701 to 1,819 ms VM CPU per call with every text file split (`6e7cb7d26`) at 1-minute load 16.2 to 16.9, and 373 to 493 ms with the lead-byte prefilter at 18.3 (382 to 454 ms at 14.0 to 14.5, of it 22 to 28 ms the listing); the 0.3 s target is missed by about 0.08 s at that load. Record: the change's design, Measurements.
## From the ops tests queued on the code server (`fix-three-load-and-selection-holes-found-on-1109`)

MEASURED 2026-11-19 on the owner's Mac (14 cores, 1-minute load 5 to 21 from other lanes), in `ops` under `MIX_ENV=test`, each call in a fresh VM, with the code server held 100 ms per request by a tracer that suspends it: `Gatehouse.PromptNames.tasks/0` went from 612 code-server requests, 305 modules loaded and 124.7 s to 4 requests, none of its task modules loaded and 0.47 s; `Gatehouse.StepKey.codes/1` over the 326 modules of `:gatehouse` and `:lagrange_ops` went from 646 requests, 323 loaded and 65.9 s to 3 requests and 0.46 s, with equal results. Under the same delay `prompt_names_step_test.exs` went from 57.8 s to 7.1 s and `gates_inputs_test.exs` from a 60 s ExUnit timeout to 13.3 s; with no delay the old calls took 165 ms and 147 ms. Both files then passed 20 of 20 under `mix gatehouse.flake --repeat 20 --load 0.5` with the delay in every run. Record: the change's task 3.1.
## From a heavy run that waited 129 minutes on dev1 (`admit-a-starved-heavy-run-within-a-bound`)

MEASURED 2026-11-20 on loop host dev1 (read only, 19:00 to 21:20 MSK): queue entry `1795104445346483-3ed9` (`mix gatehouse.step package_surface --all`) waited with `waiting: load 24 over ceiling 24` while the load was 12 to 15. Its runner, a `systemd-run --user` unit in `heavy.slice`, was alive and polling (2 min 6 s of CPU in 2 h 13 min). The heavy seat `heavy-47047` was held from 15:54 MSK by pid 598780, a RESHER staging `mix gatehouse.run prepush --base main --json`, alive 6 h 15 min with 5 min 48 s of CPU and reparented to `systemd --user`; the `:busy` answer keeps the last `waiting` text, and `status` lists no holder outside the queue. `/proc/loadavg` every 5 s, 680 samples over 3,447 s: five-minute load at most 17.98, mean 14.26, one-minute mean 14.00, not once at or over 24. Admitted tickets of the last 7 days waited 1, 1, 1, 268, 452, 730, 1,669, 4,855, 6,989 and 8,348 s; no field records which of those waits the load kept back, so `starve_after_s` stays 900 s. Record: the change's design, Measurements.
## From the bound of a heavy seat holder (`name-every-heavy-seat-holder-and-bound-its-hold`)

MEASURED 2026-11-20 on loop host dev1 (read only, the 116 `prepush` runs of `/home/dev1/loops/logs` that ended in the 7 days to 2026-11-19 21:42 MSK, each hold from its `.exit` time less the `wait` event `on: heavy_run` of its sha): the 40 green runs held their seat at most 79 min (`953df6ac` and `baf578f0`, RESHER), walls 2 to 83 min, median 39; the longest red hold was 254 min (`2374e6c4`, Lagrange); at 18:44Z the one seat holder older than 2 hours was pid 598780 (seat 47047 and host seat 47000, 5 h 50 min), and 26 more `heavy-PORT` records named gone processes. So `hold_max_minutes` defaults to 180 (79 x 2, rounded up to 30 min). Record: the change's design, Measurements.

## From five loop gaps (`fix-five-loop-gaps-found-on-1120`)

MEASURED 2026-11-20 in this repository at `origin/main` `8369bcc8e` (read only): `Runner.close/6` and the stable-part and revert commits match `{:ok, _}` on a commit the hook may refuse; `Ops.LoopRehearsal.pending/2` adds missing records only when the base resolves and the diff touches the accounting files; of 381 open changes, 233 non-draft ones have a `rehearsal.txt`, 125 have none and 23 are drafts; `2293a06c9` lets `release --force` run from a detached `HEAD`, and RESHER's lock pins `lagrange` at `80f15b1a`, before it. REPORTED 2026-11-20 by the orchestrator from dev1: RESHER runs `ac03ae0f` (a refused task commit after a passed check, unit exit 1, reaped `failed` after about 9 h of CPU) and `237ff35e` (orphaned after a green check, reaped `failed`); RESHER changes 12, 15, 194 and 195 in `ran` after a `failed` or `stalled` loop, hand-started `run --from` loops orphaned, and loop `dfd12a73` of 194 classed `change` on "no space left on device". Record: the change's design, Evidence.
## From the gaps between a change's task commits (`keep-claims-and-runs-in-step-with-main`)

MEASURED 2026-12-06: On Lagrange `server/main` `5a1f938fd3` (same query, commits since 2026-11-01 with `Change:` and `Task:` trailers): n = 1462, p50 0.12 h, p75 0.32 h, p90 1.35 h, p95 8.2 h, p99 198 h; 1364 gaps (93.3%) at most 3 h and 1383 (94.6%) at most 6 h, 19 between 3 h and 6 h. The knee stayed at 3 h, so `claim_lapse` keeps 6 h.

## From the build lock of loop commands (`end-and-repair-parked-runs`)

MEASURED 2026-11-21 on the Mac, `packages/lagrange_loop` of `server/main` `22f935357`, Elixir 1.20.4 on OTP 29, build current: one `mix lagrange.loop status` took 9 min 01 s wall at 1.6 s CPU, spent in `Lagrange.Loop.Claims.read/1`, one `git fetch` over SSH per claim (144 claims, one fetch 3.7 s, one `ls-remote` 3.2 s); `status`, `inbox` and `log` started at once printed Mix's "Waiting for lock on the build directory" 2 to 4 times each, each holder a sibling command's own beam in its start-up check (`deps.loadpaths` takes the lock for every path dependency, `compile.all` on every run, a no-op `mix compile` 2.1 s to 3.1 s), the lock free while a command body ran, and no child `mix` in the caller's checkout; `inbox` 12.7 s alone. Record: the change's design, D7, and SCR-002.

MEASURED 2026-11-21 on dev1 (load 30 to 35 on 16 cores), `/home/dev1/loops/resher` moved at 18:10 MSK: four `mix lagrange.loop run` units started at 19:04 waited on the checkout's build lock behind one RESHER compile by `app.config` until 19:13 ("Generated resher app"), twelve "Waiting for lock" lines in one run's log, each behind another holder (runs, `decide`). Source: `journalctl --user -u lagrange-loop-8ddb3f13` and `-20019fd4`. A loop command now compiles no project source (SCR-003).
## From a loop that waits for its gate (`park-a-loop-while-its-gate-runs`)

MEASURED 2026-11-21 23:22 MSK on dev1 (16 cores, load 56), orchestrator's reading of the run units, the slot owner files and the watch's decision: 15 `lagrange-loop-*` units under `turns` 12; Lagrange pool full, "0 held by parked loops, 9 by running loops"; 6 ready changes waiting on "no free slot"; 5 units in a coder turn, 2 starting a session, 3 in the gate, 2 on the build lock, 2 booting, 1 stalled. MEASURED 2026-11-21 23:27 MSK on dev1, read only, `lagrange_loop_dev1` events of the last 3 days: loops that started and ended in the window (75 Lagrange, 24 RESHER) had a turn running for 35.8 % and 27.7 % of their wall time and a gate for 30.1 % and 63.7 %; local `precommit` median 161 s, p90 1827 s (n 338) in Lagrange and 3205 s, 8161 s (n 135) in RESHER; `prepared` wall median (p90) by source, Lagrange slot 47.9 s (182.0 s, n 49), seed 446.1 s (860.4 s, n 41), cold 1340.6 s (1886.7 s, n 21); RESHER slot 35.2 s (82.8 s, n 35), seed 212.2 s (326.3 s, n 22), cold 604.9 s (727.4 s, n 10). Record: the change's proposal, Evidence, and design D2.
## From an approval made on a loop host (`keep-an-approval-made-on-a-loop-host`)

MEASURED 2026-11-22 00:40 MSK on loop host dev1, RESHER loop checkout `~/loops/resher` (detached `HEAD` at the mirror's `main`, kept by the loop_host role), reported by the orchestrator: three `mix lagrange.loop approve CHANGE` runs committed `a548ee90`, `c470bfd0` and `ac50e637` onto the detached `HEAD` and pushed nothing; no branch or remote held them until the orchestrator pushed them by hand as the mirror's `draft/approve-1122`; each approve took about 10 minutes, waiting on the checkout's shared build lock (`coding-loop/FR-509`). Record: the change's proposal, Evidence.
## From the share walk of a loop host converge (`share-only-what-drifted-in-a-loop-host-converge`)

MEASURED 2026-11-22 on loop host dev1, reported by the orchestrator: `mix host.converge --host dev-server --tags loop_host` took about 30 minutes, about 25 of them in the loop_host task that shares the checkout's directory with the loop group; it walked `~/loops`, about 152 GB, with `find`, `chgrp` and `chmod` on a converge where nothing had changed. MEASURED 2026-11-22 02:57 MSK on dev1, read only (`ls`, `stat`): `~/loops` holds the checkouts `resher` and `lagrange`, the loop root `_loop` (`accounts`, `gates`, `proofs`, `slots`, `turns`, `warm`, `worktrees`) and the view roots `resher.loop` and `lagrange.loop`; the slot pools `_loop/slots/lagrange-8671cc63` and `_loop/slots/resher-95382337` hold 305 and 33 entries; `~/loops` and both pools are group `resher`, mode `drwxrwsr-x`. Record: the change's proposal, Evidence.
## From heavy runs planning for the whole check host (`bound-a-heavy-runs-schedulers-by-its-budget`)

MEASURED 2026-11-22 on the check host (32 cores, 62 GB), reported by the orchestrator: with `GATEHOUSE_HEAVY_RUNS=3` and a lane gate budget of 40 cores (heavy weight 13), three heavy prepush test VMs ran at once, each with `-S 32:32`; a tmp-prune agent saw load 202; run 2 of `fix/tmp-stale-sweep-1122` was red only on `gatehouse_openspec` timeouts and an id reservation error; load 37 at 03:53.

MEASURED 2026-11-22 03:55 on the check host, read only: `nproc` 32, load 52.17 / 34.54 / 30.27, 44 `beam.smp` processes, 9 with `-S 32:32`; the lane gate env files set `LANE_GATE_SEATS=8`, `GATEHOUSE_HEAVY_RUNS=3` and no weight variables.

MEASURED 2026-11-22 on the check host, read only, lane gate run directories (2026-11-21 13:34 to 2026-11-22) plus `prepush-*.exit` of the last 3 days: 267 finished prepush runs, 8 green, 231 refused or busy (exit 75, 129, 143), 27 red (one interrupted run left out). Of the 27 reds, 2 (7.4%) have only timeouts among their failing tests, 9 (33%) have at least one timeout, 8 (30%) have timeouts as at least half. The `affected` step ran about a dozen test lanes at once with `--max-cases 39` or 33; no `affected` step was an overload rerun.
## From refused lane-gate entries on the check host (`queue-a-detached-lane-gate-run-instead-of-refusing-it`)

MEASURED 2026-11-22 on the check host (32 cores), read only, lane gate run directories 2026-11-21 13:34 to 2026-11-22 01:00 UTC: 266 prepush entries ended; 166 refused with every seat held and 49 with the load at or over the ceiling 48 (exit 75), 16 admitted and ended by SIGTERM (exit 143, 5 together at 17:27 UTC), 35 reached a verdict; no refusal named a stale base or a second copy of a tree. Precommit: 119 refusals (118 seats held, 1 idle core floor). Refused prepush trees: 14, knocking 11850 s in all, median 472 s, longest 4468 s, 2 not admitted within the window, 5 of 51 admissions ahead of an earlier knocking tree; precommit: 8 trees, 4681 s, median 518 s, longest 1814 s, 2 not admitted within the window, 1 of 30. Retries came every 23 to 35 s per tree.

MEASURED 2026-11-22 in the orchestrator's session transcripts on the Mac: 16 subagents made 109 direct `lagrange-lane-gate ... --detach` calls to the check host, 27 of them hand retry loops on exit 75 with `sleep 30` to `sleep 60`; no Mac heavy queue ticket names the check host.

MEASURED 2026-11-22 01:21 UTC on the check host, read only: load 45.17, steal 27.6%; 41 `beam.smp`, 30 without busy-wait off (12 lane-gate seat waiters 0.8 cores, 12 heavy runners 0.9 cores, 5 gate VMs 5.0 cores, 1 stray), 11 test and precommit children with the flags 7.3 cores, CPU over 10 s. A stray `mix precommit` in `/home/gate/manual/route-loop-checks`, SSH session 750 opened 2026-11-21 06:44 UTC, parent PID 1, 18 h 37 min old, 36% of a core. `heavy status`: 3 holders, 9 queued, each with a live waiter.

## From warm loop worktrees (`start-loop-worktrees-from-a-warm-build`)

MEASURED 2026-11-15 on the loop host dev1, the baseline of task 1.1: 30 cold preparations (`Worktree.prepare/2`: `deps.get`, `compile`, `gatehouse.githooks`), 29 by loops between 2026-11-14 and 2026-11-15 and one by hand in a fresh worktree of `main`, all `source: cold`, all `status: ok` (source: `mix lagrange.loop prepared --days 2`). Wall time median 1631 s, 90th percentile 2315 s; CPU time median 1447 s; seed hit rate 0 percent. Load average 23 to 33 on 16 cores while the last one ran. Record: commit `8c6ddf5143` on `lane/warm-build-1120` (task 1.1), carried here because the proposal is approved text.

MEASURED 2026-11-23 19:27 UTC on dev1, read only (`lagrange_loop_dev1`, `prepared` events of the last 7 days, and `ls` of `~/loops/_loop`), task 7.1 against design.md's thresholds:

| | Lagrange | RESHER | threshold |
|---|---|---|---|
| preparations (cold, seed, slot) | 289 (144, 51, 94) | 158 (36, 34, 88) | 30 or more |
| slot take wall, median | 67.1 s | 36.5 s | 60 s or less |
| slot take wall, 90th percentile | 249.8 s | 146.6 s | 180 s or less |
| CPU median of all, of cold | 376.6 s of 1546.6 s (24 %) | 36.6 s of 817.7 s (4 %) | 40 % or less |
| offline fetch hit, of all | 49.8 % (144) | 64.6 % (102) | 90 % or more |
| seed wall median (p90) | 456.2 s (913.6 s) | 229.4 s (391.0 s) | |
| cold wall median (p90) | 1163.3 s (2008.8 s) | 526.4 s (1630.3 s) | |

Lagrange misses the slot wall median and 90th percentile and the hit rate; RESHER misses the hit rate. Half of Lagrange's preparations are still cold. Disk bound: `_loop/warm` holds 6 keys (bound 4), the pools `slots/lagrange-8671cc63` and `slots/resher-95382337` hold 16 and 13 slots, and `_loop/worktrees/*` still lists 117 entries. Record: this change's tasks.md, task 7.1.
## From the overload reruns of the suites step (`rerun-an-overload-red-only-where-load-can-change-it`)

MEASURED 2026-11-24 on the prepush logs of host 217 as kept on the owner's Mac (`~/.claude/orchestrator/prepush-lagrange-gates-*.log` and `prepush-axonn-*.log`, 29 runs of 2026-11-22 and 23, read only; dev1's logs were not read): 8 overload reruns of a suites step (`affected`, `affected_platform`, `affected_product`) ran to their end, 6214 s in all, at loads 26.85 to 33.5 over ceiling 24 on `397393.fornex.cloud` and 27.78 to 29.85 over 14 on `192.168.0.152`; 5 were red again (3770 s) and 3 green (2584 s). The 2 whose first run printed a `fails alone:` line were both red again, 1013 s; 2 more such reds were stopped before their rerun ended. No green rerun followed a `fails alone:` line. Record: the change's design, Evidence.
## From the seat's door (`admit-every-gate-run-through-one-seat`)

MEASURED 2026-11-24 on the owner's Mac, 5 runs each, a light admission with nothing after it: `mix gatehouse.door probe --kind light` from the installed archive in a directory without a project took 0.275 to 0.280 s, admission included; `GateSlot.hold/3` behind the two `Code.require_file` lines of `mix.exs`, run through `elixir -e` (so without the `mix` command's own start), took 0.466 to 0.473 s. Record: the change's design, D4.
## From the core's inventory (`keep-the-core-compact`, task 2.1)

MEASURED 2026-11-24 at `5c71a6149`, read only, shell and `git grep` (counts of D1, taken at 4ed134ad5, beside them):

| Count | D1 | Now | Command |
|---|---|---|---|
| `lib` lines, engine, kernel, hosting, gen, admin_kit, web_kit, storage, resource | 55,675, 37,841, 33,151, 13,515, 13,235, 9,653, 6,679, 6,477 | 55,717, 37,879, 33,487, 13,772, 13,393, 9,716, 6,679, 6,477 | `git ls-files packages/lagrange_P/lib \| grep -E '\.(ex\|heex)$' \| xargs cat \| wc -l` |
| lines naming `studio`, web_kit, kernel, engine, hosting, admin_kit, storage | 159, 73, 36, 21, 16, 9 | 159, 73, 36, 21, 16, 9 | `git grep -ic studio -- ':(glob)packages/*/lib/**'`, summed per package |
| extension-tier modules | 95 | 95 | `git grep -lE '@moduledoc tier: :extension' -- ':(glob)packages/*/lib/**' \| wc -l` |
| extension-tier files with a callback, callbacks | 54, 355 | 61, 381 | the files above through `xargs grep -cE '^\s*@callback '`, sum of the counts over 0 |
| behaviours with a `version` callback | 3 | 3 | `git grep -lE '@callback version\(' -- ':(glob)packages/*/lib/**'` (`Flow.Step`, `Harness`, `Tool`) |
| `reaches` exceptions | 9 | 10 | `grep -cE '^    "packages/.*=>' ops/layers.exs` |

The extension figures differ by what is counted, a file against a behaviour. The tenth `reaches` row is `platform_release_template.ex`, added by fc034b173 on 2026-11-24. The ceiling of `cap-the-reaches-exceptions` starts at 10, not 9. `lagrange_hosting` gained 336 lines in a day.

## From the audit of the architecture (`audit-the-architecture`, task 2.5)

MEASURED 2026-11-24 at `5c71a6149`, read only: `authorize?: false` in `packages/*/lib`. By line, `git grep -c 'authorize?: false' -- ':(glob)packages/*/lib/**'`, summed: 936, against 932 in D2 (hosting 298 against 296, and test_kit 2, which D2 left out). By AST, the keyword pair `authorize?: false` in the parsed source, so a doc or a comment does not count: 858 (hosting 266, engine 235, kernel 170, billing 84, observability 39, model_access 31, app 12, resource 8, storage 5, admin_kit 3, web_kit 3, test_kit 2), and 8 more as `Keyword.put(_, :authorize?, false)` or `authorize?(false)`. `cap-the-unauthorized-calls` counts the AST, both forms.

## From the tenant-level metrics table (`measure-product-and-tenant-outcomes`, task 2.1)

MEASURED 2026-11-24 on dev1 (16 cores, load 78 to 102, Postgres 18.7, synchronous commit on), `ops/scripts/tenant-metrics-write-cost.sh DATABASES 500 4`: 5 databases, 690 single-row commits a second over 4 jobs, 5.80 ms each, 6,919 rows a second batched, 395 ms a rollup; 20 databases, 820 a second, 4.88 ms, 7,770 batched, 208 ms a rollup; 229 to 237 bytes a row with its indexes; an empty project database is 8 MB, and 0.40 to 0.55 s to make. The rollup figure holds the start of `psql`. The host was overloaded, so the rates are a floor. 500 databases and the page views per site are not measured here: the Mac orchestrator runs `MTR_LARGE=1 ops/scripts/tenant-metrics-write-cost.sh 500 500 16` on host 217 and reads production.

## From the loop database's connection limit (`size-the-loop-database-by-its-run-units`)

MEASURED 2026-11-25 11:00 UTC on dev1: the role's old formula gives 64 for dev1's live rows (two accounts of 10 turns, two watches; 48 when the change was written), the inventory override gives 160, the new formula gives 80 (20 turns and 8 answers x 2, 2 watches x 4, 16 for commands). In the same hour 6 run units and 0 answer units were live and the loop database held 21 sessions of its 160. Rendered with `priv/bin/render.sh` from the databases role's defaults over the rows of `~/.config/lagrange/loop_host.exs`, not by a converge.
## From the mirrors' main and the land logs on dev1 (`land-green-lanes-in-host-trains`)

MEASURED 2026-11-20 on loop host dev1 (read only, about 10:20Z, load 25): neither mirror (`/srv/git/lagrange.git`, `/srv/git/resher.git`) has a `post-receive` hook or a `forward.log`, so nothing was forwarded and the change's forward figure has no data. Of the first-parent `main` commits dated since 2026-11-13T10:00Z, Lagrange 405 of 421 and RESHER 62 of 66 have no passed prepush of their tree (a `prepush-<sha8>.exit` of 0 in `/home/dev1/loops/logs` or a green `prepush` verdict row, matched by tree; no reflog, so by commit date). The land logs (`<repo>/.git/lagrange/land/log.jsonl`) hold no landing: Lagrange 17 and RESHER 3 outcomes since 2026-11-17, all `failed` (12 at step `owner`, 7 at `gate`, 1 at `conflict`), and no queue-entry time, so queue-to-landing minutes have no figure yet. Record: the change's task 4.1, left open.
## From staging on a host prepush row (`stage-a-main-whose-host-prepush-row-is-green`)

MEASURED 2026-11-22 09:35 MSK on loop host dev1, read only, the steward's decision log `/var/lib/lagrange/steward/decisions.tsv` and the host verdict stream `/var/lib/lagrange/verdicts/stream.jsonl`, from the steward's first pass (2026-11-19T19:47:55Z) to its last row (2026-11-22T05:58:55Z): 0 `deploy` actions ending in "the row is not a green prepush row of a commit", and 0 `deploy` actions of any result; all 506 log rows and all 492 stream `steward` rows are `answer`. The stream holds 5 green `resher` `prepush` verdicts in that window, the trigger of policy entry `deploy-resher-staging`, and none got a `deploy` action. Record: the change's task 2.1.
## From derived verification (`derive-verification-from-declarations`)

MEASURED 2026-11-25 on 130 as dev2, task 1.3 (stage 1, the inventory of `Lagrange.Resource.TestKit.Kit`): of `lagrange_resource`'s compiled modules in the test env (lib, test_kit, test/support), 0 use `Lagrange.Resource.Verification`, so the inventory over them lists 0 facts. On the kit's fixture `Lagrange.Resource.TestKit.KitTest.Ticket` (4 actions, one `outcomes`, one `transition`, one `state`, one `untested`, attribute multitenancy, one identity): 13 facts, 7 covered, 1 `custom`, 5 uncovered (1 identity and 4 attributes, which `verification/FR-1243` covers in stage 5). The engine's fixtures and RESHER were not measured: the example laws run through `Lagrange.Examples`, which sits in `lagrange_engine`'s test kit until `derive-a-products-tests-from-its-declarations` moves it. Record: this change's tasks.md, task 1.3; carried here because design.md is approved text.

MEASURED 2026-11-25 on 130 as dev1 (load 73 to 84, `--max-cases 2`, median of five), task 9.1 (stage 9, selection by declaration) at `f36417619` with the fix of the same commit: the one kit suite of Lagrange with tests, `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs`, runs 38 tests in 10.9 s of test time and 41.6 s of wall, before and after alike. A diff of one tenancy resource leaves none of them out: `lagrange_engine`'s flow kit reaches the kernel, so in this tree a kernel change is a kit change, and the suite's three resources are in each other's closure even without it. The selection does narrow where no kit reaches the file: a diff of `Lagrange.Observability.Source` leaves out 266 declarations, six of the seven others of its domain. Before the fix a diff of any of these left out none, since a domain that says `use Lagrange.Domain` named no declaration and any directory called `test_kit` counted as a kit, and a kit change did not select a suite whose `domain:` stands on its own line, this one among them. The suite is 32 lines, its two pinned files 65; the inventory of the kernel lists 0 facts, since no kernel resource uses `Lagrange.Resource.Verification`. `lagrange_observability`'s and `lagrange_hosting`'s kit suites were not timed: the first has 0 tests, the second was not built. RESHER runs no kit suite at its pin, so its figures are not recorded. Record: this change's tasks.md, task 9.1.

## From a product's derived tests (`derive-a-products-tests-from-its-declarations`)

MEASURED 2026-11-30 on the owner's Mac (local), load 50 to 56 on 14 CPUs, lane products-1130, under the platform default product that now holds the member's membership and the sandbox: task 1.1, `lagrange_engine`'s `test/promoted/specify_code_with_contracts_and_examples` and `test/lagrange/verification`, 30 tests, 5.7 s of test time, 30.5 s of wall; task 4.3, `packages/lagrange_kernel/test/lagrange/examples/kernel_domains_test.exs` with no `product:`, 38 tests under each gate, `LAGRANGE_GATE=prepush` 4.5 s of test time and 20.0 s of wall, `LAGRANGE_GATE=precommit` 6.3 s and 24.7 s, every resource run since the diff touches the kernel's test kit. `lagrange_billing`'s domain under the same default product, with no product file of its own: 19 derived tests pass; 21 actions are named as refused to a member, 6 as unbuildable, and `CreditGrant.read` and `.spendable` are skipped because a seeded grant breaks the check `credits_left_within_credits`. Record: this change's design.md, tasks 1.1 and 4.3.

MEASURED 2026-12-01 on the owner's Mac (local), lane kitfix-1201, change `fix-the-derivation-faults-the-billing-probe-found` task 10.1: `lagrange_billing`'s `derived_examples_test.exs` with `derive: [:constraints, :identities, :read_back]`, 168 derived examples, 5 runs, 169 of 169 tests passed in each run, 0 distinct failures, so none of the 27 kit faults of that change's design.md shows; probe faults 1, 2, 3, 4 and 9 no longer appear. Mutant kills not measured (SCR-001: no repository mutator covers DSL declarations).

MEASURED 2026-12-01 on the owner's Mac (local), lane laws-1201, change `run-the-platform-domains-under-their-laws` task 1.1: `lagrange_billing` full `mix test` run warm, before the move (hand `test_helper.exs`, 131 tests) 5.8 s of wall and 2.2 s of test time, after the move to one `start_platform/1` call and `config/test.exs` (142 tests, the access matrix and the other derived suites now mounted) 5.6 to 9.4 s of wall over 3 runs. CI-host figures are the orchestrator's to append. Record: this change's tasks.md task 1.1.

MEASURED 2026-12-01 on the owner's Mac (local), lane laws-1201, change `run-the-platform-domains-under-their-laws` task 2.1, test time of a full `mix test` per package, hand helper with `derived: false` (before) against one `start_platform/1` call and `config/test.exs` (after): `lagrange_kernel` 59.2 s (1145 tests) to 59.0 s (1146); `lagrange_engine` 45.5 s (853) to 45.9 s (853, its domain dropped with a reason); `lagrange_observability` 0.9 s (74) to 1.4 s (82); `lagrange_storage` 6.5 s (213) to 6.6 s (213, its domain dropped with a reason); `lagrange_hosting` and `lagrange_model_access` did not run locally (`elixir_make` is not built). CI-host figures are the orchestrator's to append. Record: this change's tasks.md task 2.1.

## From the test kit verification after kit-1201a and kit-1201b (kit-verify-1201)

MEASURED 2026-12-01 on the owner's Mac (local), host load 6 to 231 from other work, before `ad1e926628` against after `b4757cc043`, `--seed 1`, `mix test --only derived` per package: model_access 40 tests 4.0-4.7 s against 37 tests 5.0-5.9 s; kernel 38 tests 6.1-6.9 s against 36 tests 10.6-10.9 s (about +70 %, read_back draws); billing 77 tests 9.0-9.7 s against 75 tests 8.7-9.5 s; storage 0 tests in both. Under the lane env (`LAGRANGE_GATE=precommit LAGRANGE_TEST_KIT_MOUNT=0 MIX_TEST_PARTITION=x`) model_access runs 0 tests in both trees; kernel passes as untouched skips in 22 s.

MEASURED 2026-12-01 on the owner's Mac (local), same trees, 12 planted faults on model_access (F3 on billing with read_back enabled): after plain 9 of 12 caught (misses F7 unbuildable raise, F8 outcomes with no companion, F12 under the precommit gate), before about 3 of 12; under the lane env 0 of 10 model_access faults caught in either tree. F11 (unseeded flip) is caught every run but its failure set varies under one seed: before 1 to 4 failures, after 3 to 5. Kit fixtures for F4/F5: before 7 of 10 plain, 2 of 10 lane; after 10 of 10 both. Kit child-run files: before 14 plain, 11 of 14 lane; after 19 of 19 both.

MEASURED 2026-12-01 on the owner's Mac (local), `mix gatehouse.flake --load 0.7`, three packages in parallel (about 2 per scheduler in all), stopped at load 231: after model_access 4, kernel 6, billing 4 runs of 20 asked; before model_access 0, kernel 1, billing 1 of 5 asked; 0 failed runs. Same-seed determinism, before tree: the 16 register draws are equal across two seed 1 runs, the 11 rotate seeded rows differ (identity values from `System.unique_integer`, `given.ex:332`, unchanged in after). Read_back fields compared per write, average: model_access 1.25 against 2.50, kernel 0.50 against 1.08 (401 writes, 128 compare 0, 99 invalid), billing none. Metric 1 (mutation kill) not measured, cut for time. Report: `docs/measurements/kit-verify-1201.md`.

## From the second test kit verification after kit-1201c (kit-verify2-1201)

MEASURED 2026-12-01 on the owner's Mac (local), host load 15 to 60 from other work, now `ee4ea5f877`, `--seed 1`, `mix test --only derived`: model_access 37 tests 3.9 s (wall 15.9 s); kernel 37 tests 7.6 s (17.8 s); billing 173 tests 13.5 s (17.8 s); storage 0 (Assets left out by config). Under the lane env model_access runs 0 tests (exit 1), kernel 35, billing 162; with the mount on and the precommit gate (the kit-1201c mount-on lane) 37 / 37 / 173.

MEASURED 2026-12-01 on the owner's Mac (local), `ee4ea5f877`, 12 planted faults (model_access, F3 on billing's committed config): plain and mount-on lane 9 of 12 (misses F7, F8, F11); a full `mix test` catches F7 and F8 (810 tests, 70 s); lane env alone 0 model_access tests. Same seed: 226 of 227 draws equal.

MEASURED 2026-12-01 on the owner's Mac (local), `ee4ea5f877`, `mix gatehouse.flake --repeat 20 --load 0.7`, packages one after another: model_access 792 s, kernel 459 s, billing 642 s, 0 failed runs of 60.

MEASURED 2026-12-01 on the owner's Mac (local), `ee4ea5f877`, mutation by hand script (`--max-failures 1`, 6 jobs): model_access StoredInTenant + Changes.Validate 20 mutants, derived alone 8 killed, hand alone 13, union 14 (273 s); billing changes + rates 156 mutants, derived 38, hand 63, union 82 (1087 s); `renew.ex` 38 of 50 survive both.

## From the third test kit verification after kit-1201e (kit-verify3-1201)

MEASURED 2026-12-01 on the owner's Mac (local), `5bf3d16cfc`, `--seed 1`, `mix test --only derived`: model_access 40 tests 4.1 s (wall 10.7 s); kernel 43 tests 6.8 s (11.0 s); billing 176 tests 13.0 s (17.1 s); storage 0 (Assets left out by config). Under the lane env the same 40 / 43 / 176 (the mount switch is ignored on a run that names no file); in the mount-on gate lane with no diff 40 / 43 / 176, all untouched.

MEASURED 2026-12-01 on the owner's Mac (local), `5bf3d16cfc`, 12 planted faults (model_access; F3 billing; F4 kit fixtures): 12 of 12 caught plain, under the lane env and in the mount-on gate lane; F11 caught on seeds 1 to 9. Same seed: 227 of 227 draws equal over three runs.

MEASURED 2026-12-01 on the owner's Mac (local), `5bf3d16cfc`, `mix gatehouse.flake`: `--load 0.7` 20 runs each, model_access 250 s, kernel 166 s, billing 341 s, 0 failed of 60; `--load 2` model_access 3, kernel 2, billing 1 runs, 0 failed, about 200 to 370 s a run.

MEASURED 2026-12-01 on the owner's Mac (local), `5bf3d16cfc`, mutation by hand script, serial (`JOBS=1`, `--max-failures 1`): model_access StoredInTenant + Changes.Validate 20 mutants, derived alone 8 killed, hand alone 8, union 9 (595 s); billing `renew.ex` 50, derived 2, hand 46, union 46 (539 s); `change_plan.ex` 23, derived 6, hand 19, union 20 (231 s). A 6-job run of the same 20 model_access mutants flips 7 of 20 between two runs (build race and timing tests), so the 6-job row of kit-verify2-1201 above is an upper bound. Draft: `give-each-mutation-worker-its-own-build`.

## From a gate run's connections and its cluster (`bound-a-gate-runs-connections-by-its-cluster`)

MEASURED 2026-11-24 on 130 as dev2, reading check host 178 only through `psql` selects and `/proc/loadavg`: 178's cluster has `max_connections` 200 and `nproc` 32; at the reading it held 15 sessions and the load read 19.05 37.05 28.53. A RESHER lane-gate run of seat 1 (tree 33677eb3d6e1, gate2) planned `lanes 3, cases 10 each of 31, pinned` and started 31 lanes of `--max-cases 10` together, a pool of 10 each, so 310 connections of 200: in 50 s 535 lines carried `53300` (80 `too many clients`, 455 reserved slots), then 13 `failed to start child: Oban`, 20 checkouts dropped after about 30000 ms and 3 timeouts of 180000 ms; the run ended `exit=1`. The same tree's next run (gate3) planned `cases 4 each of 24` and started 32 lanes of a pool of 4, 128 connections: 0 lines of `53300`, 0 dropped checkouts, 0 timeouts of 180000 ms, and it ended `exit=124` at the 3600 s wall time. Record: that change's design.md, Evidence; task 4.1.

## From a base advisory at the lane gate (`report-a-base-advisory-as-a-base-finding`)

MEASURED 2026-11-25 on loop host dev1, read only, the baseline of task 2.1: the 2026-11-19 verdict stream of `~/loops/lagrange` (42 rows, all `precommit` or `openspec.check`, 6 failed) names no `deps.audit` finding, so the count comes from the loop's prepush logs of that day (`~/loops/logs/prepush-*.log.gz` with mtime 2026-11-19): 20 Lagrange prepush runs, 1 failed at `deps.audit` on a diff that changes no lock row (`prepush-e1796667`, branch `land/1118g`, `idna 6.1.1 - EEF-CVE-2026-117678`; no commit from 2026-11-18 to its tip `e1796667018b` touches a `mix.lock`), 12 ran it clean (after `3ee1828ea` raised swoosh for the advisory), the others did not reach it. Command: `zgrep -n 'deps.audit' prepush-*.log.gz` over those files, then `git log --since=2026-11-18 e1796667018b -- '*mix.lock'`.

## From RESHER runs parked on an approval (`answer-a-parked-run-when-the-base-changes-its-change`)

MEASURED 2026-11-23, read only, from the loop database `lagrange_loop_dev1` (`task_runs`, `events`) and the RESHER loop root's `main` reflog on dev1, times UTC: RESHER runs of change 203 (tasks 1.1 and 6.1, run 9a72bf2c), 217 (task 4.1) and 220 (tasks 1.1 and 2.1) parked asking for an approved contract, and the orchestrator answered each by hand that main held the approval; run 9a72bf2c alone needed five answers. The two answers of 2026-11-22 22:00 and 22:01 came while main stood at a5c0ed02, before the approved `contract.yaml` landed in 6c442acb at 04:10: no `base_merged` followed, and the run parked again with the same ask a second later. Once main held the approval the answers merged it: `base_merged` a5c0ed02 to d76cfa2a for 203 at 05:00 and for 217 at 05:13, d76cfa2a to 47455a80 for 220 at 06:07. Seven hand answers in all whose only content was "the base has it, merge it". Orchestrator units on dev1 that day: record-only commands 4 to 26 s, `status` 57 to 149 s, answers that ran the coder's turn in the unit 302 to 2021 s (`orch-rs-*` units).
## From the asks of a change with no contract (`ask-no-contract-approval-without-a-contract`)

MEASURED 2026-11-22 on change 217, which has `skip_specs: true` and no `contract.yaml`: its coder for gate tasks 2.2 and 4.1 asked twice for an orchestrator reapproval of a `contract.yaml` that does not exist. The two asks cost two orchestrator answers and two full opus turns, all spent on an approval that had nothing to approve. Record: the change's task 3.1.

## From the per-blob source scans (`check-source-rules-per-changed-blob`)

MEASURED 2026-12-05 on the workstation (14 cores, 1-minute load 6 to 8 unless named), tree `5b7fdead95`, one `mix gatehouse.step <step>` per run, wall seconds with the Mix boot; cold is `GATEHOUSE_ALL=1` (no source scan, project pass or step key read), warm the run after a keyed one: `source_rules` cold 157, warm 103; `prompt_names` 8 and 7 (blocked by a finding main holds too); `registries` 19 and 12; `tree_guards` 24 running its 14 guard files with no closure pass, 9 with every guard passing (`GATEHOUSE_ALL` does not make it cold, `testing/FR-1119`); `gettext` cold 84 (4 catalogues), first keyed 59, warm 37 (none due); `boundary.packages` cold 516 (its last minute beside a second copy), first keyed 93 and warm 56 at load 19 to 20. Record: the change's task 1.1.

MEASURED 2026-12-05 on the workstation (load 7.5 to 12.5), a replay of the 5 oldest of the 40 newest non-merge commits of `main` in one clone, in order, with the source rules of `5b7fdead95` in one VM: per tree, `Gatehouse.SourceRules.findings/3` warm on the cache the trees before it left, then cold under `GATEHOUSE_ALL`. Warm and cold findings were equal on 5 of 5 trees (320, 317, 34, 34, 56 findings). Warm took 98.8 to 102.3 s, cold 132.6 to 154.9 s, a ratio of 0.66 to 0.77, also on one- and two-file changes (0.68, 0.66). The 20% bound of task 3.2 is not met for `source_rules`; which rules keep the warm time was not measured per rule. Record: the change's task 3.2.
## From the watch's schedule (`stabilize-the-watch-schedule`)

MEASURED 2026-12-04 on 130, read only, from the export of `lagrange_loop_dev1`, the watch journal and the inbox taken 05:15Z (`loopdata-1204`): in 7 days the Lagrange loop converged 10 loops and failed 234, RESHER 9 and 164. The journal held 30000 lines from 05:53 to 08:09 (+03:00), 46 ticks of about 650 lines; each tick printed the same start of `claim-a-change-for-a-named-branch`, `hand-each-coder-task-its-context-pack` and two more, refused because parked loop 75fb1208 keeps `hand-each-coder-task-its-context-pack` (132 `start_refused` in 7 days, 30 of the last 42 for that change). In tick 10, of 641 waits: 329 on a dependency, 152 on "no free slot of .../lagrange-8671cc63: 0 held by parked loops (), 1 by running loops" with `slots: 12` and one owner file (the start rule counted 4 changes of the refused line and 6 lines lost to claims as 11 slots), 98 on "its loop X ended failed ...; the watch does not start it again until mix lagrange.loop resume", 36 on the path lock of `docs/agents/measurements.md`, 9 on `ops/lib/gates.ex`, 3 on claims kept from stopped loops c83ba170, 27f972a3 and 383c8c09 (47 ticks each). Of 41 `crashed` events, 13 were `platform` and 27 `change`, 24 of those the loop database's `Postgrex 57014 query_canceled` in `Store.Hold.lift`. Commands: `awk` and `grep` over `watch-lagrange-tail.log`, `ev-start_refused.tsv`, `ev-crashed.tsv`, `loops-7d.tsv`; `ls` of the pool directory. Record: that change's proposal.
## From a read-only loop command beside a compile (`coding-loop/FR-509`, lane `lgloopcrash-1204`)

MEASURED 2026-12-04 on loop host dev1, lane worktree, real `mix` (not the shim), `MIX_ENV=dev` on a current local build, while another process held Mix's build lock on that build path for 150 s (as `mix compile` holds it): `mix lagrange.loop status` took 206 s before (147 s waiting on the lock in `deps.loadpaths`, then the no-op path dependency compiles, then the report) and 71 s after (`deps.loadpaths --no-deps-check` in 0.5 s, no lock, the rest the report's own body); without the lock both took 69 s to 85 s at host load 8. The status body itself is the next cost.

## From a checkout with no local main (`bring-the-base-by-its-mirror-ref`)

MEASURED 2026-11-22 on dev1, RESHER loop: the checkout `~/loops/resher` had no local `main` branch, only `origin/main`. Run 152 task 2.3 (loop branch `501ac85f`) came back "blocked: 1.1, 1.2, 2.2 missing" although `main` held all three. 8 loop branches were 0 commits ahead of the base and stale; a helper fast-forwarded them by hand. Record: the change's task 3.1.

## From the health pass of a loop host (`bound-the-health-pass-to-seconds`, `deployment/FR-2637`)

MEASURED 2026-12-12 on 178. Before, load 42 to 55: the pass's collector ran 600 s, reached 1.2 GB and was killed in the seat `du`. After, load 70 to 74: the pass mode took 1.6 s (3 runs) at 7 MB. Record: the change's design.md.

## From the package_surface step (`bound-the-package-surface-steps-memory`, `gates/FR-1999`)

MEASURED 2026-12-18 on 178 seats, `precommit-step:package_surface` alone. Before: unit peak 12212 and 10099 MB, anon 9598 and 8495 MB, BEAM `VmHWM` 10030 MB, wall 1589 and 2719 s; workers of `globbed/1` held 243 MB each, copies of a `find /tmp` listing a stray `/tmp/.git` started. After: unit peak 2072 MB, anon 1211 MB, wall 762 s, the same 842 finding lines. Record: the change's design.md.

## From the pin moves of a product's watch (`keep-the-loop-checkout-ready-before-a-command-runs`, `coding-loop/FR-741`)

MEASURED 2026-12-24 on 178, RESHER watch, by the orchestrator: 5 restarts by exit 75 (01:53, 02:55, 08:50, 12:15, 13:16 MSK), each followed by 25 to 47 min with no watch event; the move that began at 13:16:47 ended at 13:47:32. At 13:36 a child `mix` of the watch had used 13 CPU minutes in 4 minutes and no brief, answer or start went through. Record: the change's task 1.1.

## From recorded zero-test files and own-time predictions (`record-every-test-file-and-predict-from-its-own-times`)

MEASURED 2026-12-30 on 178, read only, the two narrowest ended Lagrange prepush logs in `~gate/loops/logs` (`prepush-1ba46234.log`, 20 items; `prepush-4e4906c3.log`, 38 items), both after `c147a7f2f`: no lane ran only zero-test files (their 3 `Result: 0 tests` lines are mounted lanes whose tests were all excluded; a zero-test file inside a lane with tests does not show in a log). Machine-global items, predicted then run: `lagrange_hosting` 13 files 142 s, 207 s (within the factor of 2); `lagrange_test_kit` 1 file 0.2 s, 17 s and 0.1 s, 18 s (`prediction miss`, `no recorded time: test/lagrange_test_kit/async_default_test.exs`; start overhead 16.1 s of the first). Axonn not read: its logs are not on 178. Record: the change's task 3.1.

## Moved from admit-every-start-through-one-measured-room

- [ ] Record MEASURED in design.md: load5 per core, CPU and IO pressure and DBConnection errors per hour a day after the landing, against 2026-12-19. {tier: deep} (from admit-every-start-through-one-measured-room 4.2)

## Moved from cut-a-loop-hosts-writes-on-a-rotational-disk

- [ ] Record MEASURED in design.md: IO pressure `full avg60`, jbd2 and seat write MB/s, against 2026-12-20. {tier: deep} (from cut-a-loop-hosts-writes-on-a-rotational-disk 5.2)
