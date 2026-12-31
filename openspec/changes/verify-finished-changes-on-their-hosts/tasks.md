## 1. Order

- [ ] 1.1 Group the tasks below by host and by reading: one converge of 178 serves every task that waits for one, and one reading of a week of prepush logs serves every task that counts them. Write the groups in this file under this task. Verify: each task below is named in one group. {no-behavior: a plan of readings} {tier: standard}

## 2. Moved from admit-only-ready-worktrees

- [ ] 2.1 Over 7 days no gate run ends on a lock mismatch or the disk floor, and the `/tmp/gl-*` count stays under 50 (`coding-loop/FR-691`). (from admit-only-ready-worktrees 2.2)

## 3. Moved from alert-a-check-host-that-refuses-the-loop

- [ ] 3.1 {needs: person} {no-behavior: a converge} After landing, converge the loop hosts' `health` tag. Verify `checkhost-*.txt` appears in the collector directory of 217. {tokens: 3000} {tier: standard} (from alert-a-check-host-that-refuses-the-loop 2.2)

## 4. Moved from alert-a-seat-under-ninety-percent-busy

- [ ] 4.1 {no-behavior: a measurement} {needs: host 178} Seven days after 178's loop store records its first `seat_tick` event (after `count-a-seat-on-a-host-without-lanes` 1.1 runs there, or 178's inventory row sets `lanes`), count the seat-hours of those 7 days with a share under 90% and no `no_work` minute, from `mix lagrange.loop metrics`, as `MEASURED <date>` in `docs/agents/measurements.md`, with the date of the first tick. Verify: the figure, the first tick's date and the command are written there. {tokens: 10000} {tier: standard} (from alert-a-seat-under-ninety-percent-busy 2.1)
  Reworded by `scr/001-the-loop-host-records-no-seat-ticks-to-measure.md` (accepted 2026-12-11).

## 5. Moved from bound-what-the-loop-puts-into-a-context

- [ ] 5.1 {needs: person} {no-behavior: a live reading} After the platform is on host 178, the orchestrator reads `mix lagrange.loop brief --orchestrator | wc -c` (at most 8,192 and the lines outside the body) and `mix lagrange.loop status | wc -c` (at most 16,385) on the RESHER loop, and records both in `docs/agents/measurements.md`. {tokens: 5000} {tier: mechanical} (from bound-what-the-loop-puts-into-a-context 5.2)

## 6. Moved from clear-a-dead-holders-backup-lock

- [ ] 6.1 {person: person/001-converge-axonn-and-confirm-files-prune.md} On the Axonn production host, converge the new role, run `axonn-backup-files-prune.service` once, and confirm `files-prune` reads ok in the status reader and `mix host.deploy` exits 0. Record the cleared lock's `signal=` line. {no-behavior: a recorded run on a real host; the logic is graded by 1.1 to 2.1} {tier: standard} (from clear-a-dead-holders-backup-lock 3.1)

## 7. Moved from count-a-seat-on-a-host-without-lanes

- [ ] 7.1 {needs: host 178} {no-behavior: a measurement} One hour after the pin carrying 1.1 runs on 178, count the `seat_tick` events of that hour in `lagrange_loop_gate.events` and record the figure here as `MEASURED <date>`, against 0. {tokens: 5000} {tier: mechanical} (from count-a-seat-on-a-host-without-lanes 2.2)

## 8. Moved from give-loop-coders-a-haiku-scout-and-a-stable-prefix

- [ ] 8.1 {needs: person} {no-behavior: a measurement on a running loop host} {tier: mechanical} A day after converging 217: compare first-call cache write, scout share, gap rewrites and tokens per closed task in `mix lagrange.loop metrics --tokens --days 1` with the 2026-12-08 figures of design.md, and apply the guards of its Observability section (from give-loop-coders-a-haiku-scout-and-a-stable-prefix 5.1)

## 9. Moved from keep-the-git-environment-out-of-tests

- [ ] 9.1 Converge the loop host role on 178. Verify `/home/gate/loops/lagrange` reads `core.bare = false`. {no-behavior: a converge} {tokens: 5000} {tier: gate} (from keep-the-git-environment-out-of-tests 4.1)

## 10. Moved from key-each-gate-step-on-its-own-inputs

- [ ] 10.1 Measure the tick-only commit (one line of a `tasks.md`) and a one-file `lib/` edit, three runs each, with the load average; write them MEASURED under "Commit gate" in `docs/agents/measurements.md`; verify the heading holds the new rows with a date and a load. {no-behavior: a measurement} {tier: standard} (from key-each-gate-step-on-its-own-inputs 1.1)
- [ ] 10.2 Measure the tick-only commit again and `pubsub_check` failures over a day; write both MEASURED; verify the tick row is below the 1.1 row. {no-behavior: a measurement} {tier: standard} (from key-each-gate-step-on-its-own-inputs 5.1)

## 11. Moved from let-a-host-account-read-product-databases

- [ ] 11.1 {needs: host axonn-prod} Apply the host steps below; this change applies none of them. {no-behavior: host steps} {tier: standard} (from let-a-host-account-read-product-databases 2.1)

## 12. Moved from partition-a-full-suite-by-its-seats-cores

- [ ] 12.1 After 1.1 to 3.1 land and RESHER's pin moves, run a RESHER prepush on the loop host with the start reading at 1 lane (loops coding), before and after, and record under design D5 with `MEASURED <date>` and a row in `docs/agents/measurements.md`: the test step's wall, its CPU over wall, each partition's wall, the slowest over the mean, and the highest five-minute load sample of the step against the ceiling. Verify the row names all five figures for both runs. {no-behavior: a measurement} {tokens: 20000} {tier: standard} (from partition-a-full-suite-by-its-seats-cores 4.1)

## 13. Moved from prepare-browser-tests-on-every-gate-host

- [ ] 13.1 {person: person/002-converge-the-browser-hosts.md} {no-behavior: a converge of real hosts; the logic is graded by 1.1 to 3.1} Converge the check host 178 and the loop hosts from their host repositories (`mix host.converge`, a dry run first), then RESHER prepush through the lane gate passes its browser tests. {tier: standard} (from prepare-browser-tests-on-every-gate-host 4.1)

## 14. Moved from push-a-lane-by-one-gated-command

- [ ] 14.1 After the next orchestrated run of at least five lanes, count from the lane reports how many lane branches the orchestrator still pushed by hand and how many lanes refused to push, and record both in the design's Measurements with `MEASURED <date>`. {no-behavior: measurement only} {tier: standard} (from push-a-lane-by-one-gated-command 2.2)

## 15. Moved from queue-heavy-runs-and-wait-on-them-by-id

- [ ] 15.1 {person: person/003-check-the-queue-wiring-on-the-loop-host.md} On the converged loop host, check that a `lagrange-prepush` start with every seat busy enqueues its run and `--wait` waits for it by id, and that the boot unit and `heavy.slice` are installed. Verify the role's Molecule scenario and `mix host.converge --check` on staging. {no-behavior: host wiring graded by its existing script tests and scenario} {tier: standard} (from queue-heavy-runs-and-wait-on-them-by-id 2.1)

## 16. Moved from refuse-a-prepush-whose-base-and-mirror-diverge

- [ ] 16.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, run a prepush with a base ahead of its mirror and record the seconds to the refusal; oracle: under 10 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tier: standard} (from refuse-a-prepush-whose-base-and-mirror-diverge 2.1)

## 17. Moved from report-the-loops-autonomy-vitals

- [ ] 17.1 Run `mix lagrange.loop metrics --autonomy` on the loop host and record its figures against the lane loopaudit-1125 baseline in `docs/agents/measurements.md` as MEASURED. {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from report-the-loops-autonomy-vitals 2.2)

## 18. Moved from retire-a-dropped-serve-unit-and-alert-a-system-restart-loop

- [ ] 18.1 {no-behavior: a converge} Converge the `loop_host` role on 178, then verify `systemctl status lagrange-console-serve.service` reports the unit not found, the converge output names `retired /etc/systemd/system/lagrange-console-serve.service`, and a second converge retires nothing. {tokens: 5000} {tier: gate} (from retire-a-dropped-serve-unit-and-alert-a-system-restart-loop 3.1)

## 19. Moved from route-a-loop-host-to-its-own-seats-first

- [ ] 19.1 {needs: person} {no-behavior: a fleet edit and converges on real hosts} After landing: give `check-178` `role: [:loop, :check]` in `dev-server-host` `ops/fleet.exs`, converge 178, then 130. Verify `/etc/lagrange/mix.env` on 178 names `gate@178.172.172.255` first and a mix run of a loop on 178 takes a seat of 178. {tokens: 5000} {tier: standard} (from route-a-loop-host-to-its-own-seats-first 2.2)

## 20. Moved from route-each-task-by-its-tier

- [ ] 20.1 {needs: person} {no-behavior: a backfill run over four repositories} {tier: mechanical} After landing: run `mix gatehouse.openspec.tier --write` in Lagrange, RESHER, Axonn and Reelsberry, each as its own commit through that repository's gates, and record the tier counts per repository in this change's design.md. (from route-each-task-by-its-tier 4.1)

## 21. Moved from run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator

- [ ] 21.1 Person: add `lagrange_loop_operator: loopops` and `lagrange_loop_operator_keys` to the dev-server-host inventory, converge `loop_host` on 130.17.17.61, sign the `dev2` account in under `dev1` with the command the converge prints, and read back that `find /home/dev1/loops/_loop/worktrees/*/*/{_build,deps} ! -user dev1` prints nothing. {no-behavior: host step} {tokens: 5000} {tier: standard} (from run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator 4.1)

## 22. Moved from run-one-steward-pass-in-shadow

- [ ] 22.1 After 2.1 lands and staging runs it, run one shadow pass on the staging loop host as the steward's account with the host's policy (`mix lagrange.loop steward --dry-run`), and record under this task the records, the escalations it would make and the model's usage, `MEASURED <date>`. This record stands for task 3.2 of `steward-the-loop-host-by-a-written-policy`. Verify: the records are pasted here and the steward's state file and the inbox on the host are unchanged. {no-behavior: a measurement} (from run-one-steward-pass-in-shadow 2.2)

## 23. Moved from run-small-test-items-of-a-directory-in-one-beam

- [ ] 23.1 {no-behavior: measurement} After 2.2 reaches the Mac, read the per-item overhead lines of three `affected` runs: items under 10 s of ExUnit time, the tail after the last item of 10 s or more, and the overhead median per directory; oracle: at most 8 small items and a tail under 60 s, and the 10x floor within bounds; `MEASURED <date>` in `docs/agents/measurements.md`. If the median overhead differs from the 10x rule's basis, set the factor from it. {tokens: 15000} {tier: standard} (from run-small-test-items-of-a-directory-in-one-beam 4.1)

## 24. Moved from run-the-cheap-stage-before-a-seat-wait

- [ ] 24.1 {no-behavior: measurement} After 2.1 reaches dev1, record for one week each prepush that ended in a cheap red and its seat wait; oracle: 0 s of seat wait for each; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from run-the-cheap-stage-before-a-seat-wait 3.1)

## 25. Moved from run-the-product-canary-after-the-landing

- [ ] 25.1 With the orchestrator's go-ahead, converge dev1 through its host role, land a harmless commit and record `MEASURED <date>`: the wall time from the landing to the canary row, the products' lines and the host load. Done when `docs/agents/measurements.md` holds the line and `lagrange-verdicts` shows the row. Axonn source must not be put on dev1. {no-behavior: a measurement and a converge} {tier: standard} (from run-the-product-canary-after-the-landing 4.1)

## 26. Moved from stop-a-prepush-at-a-red-judged-step-and-print-its-error

- [ ] 26.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, force a red `loop.rehearsal` in a prepush and record the seconds from that red to the exit; oracle: under 60 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tier: standard} (from stop-a-prepush-at-a-red-judged-step-and-print-its-error 3.1)

## 27. Moved from stop-a-prepush-at-its-first-cheap-red

- [ ] 27.1 {no-behavior: measurement} After 2.1 reaches dev1, count over one week the prepush runs whose log shows an `affected` lane line after a cheap step's red, and the seat seconds of runs ended by a cheap red; oracle: 0 such runs, and a red run's tail after its first cheap red under 60 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from stop-a-prepush-at-its-first-cheap-red 3.1)

## 28. Moved from stop-the-serve-crash-loop-and-the-shared-key-refusal

- [ ] 28.1 Converge the loop host role on 178, then `systemctl daemon-reload` and `systemctl reset-failed lagrange-console-serve.service`. Verify the unit is inactive (condition failed) rather than restarting, and `stat -c '%U %G %a' /etc/lagrange/fleet.key` reads `lagrange-keys LOOPGROUP 640`. {no-behavior: a converge} {tokens: 5000} {tier: gate} (from stop-the-serve-crash-loop-and-the-shared-key-refusal 3.1)

## 29. Moved from take-heavy-run-turns-across-a-hosts-products

- [ ] 29.1 {person: person/004-measure-two-products-prepush-together.md} Start the RESHER and Lagrange `prepush` together on the loop host twice and record the wall-clock and the timeout count under this task with `MEASURED <date>`. {no-behavior: a measurement} {tier: standard} (from take-heavy-run-turns-across-a-hosts-products 2.2)

## 30. Moved from derive-gate-records-on-the-proven-tree

- [ ] 30.1 After landing, count the next 50 host prepushes from {tier: standard} (from derive-gate-records-on-the-proven-tree 4.2)
  `~/loops/logs/prepush-*.exit` and `.log`: reds whose only failed step is
  `loop.rehearsal` or a baseline step on rows outside the diff, and the
  green share. Record them as MEASURED in `docs/agents/measurements.md`.
  Done when the figures are recorded against the Metric targets.
  {no-behavior: a measurement}

## 31. Moved from dispatch-only-work-that-can-move

- [ ] 31.1 Count on the store, per day for the 7 days before and after landing, the `settled` events of the classes `not_a_blocker`, `unclassified`, `over_budget`, `waits_on_task` with and without `in_session`, and the `skipped` events whose reason reads "as its last stop named"; record the figures here. {no-behavior: a measurement} {tier: mechanical} (from dispatch-only-work-that-can-move 1.4)

## 32. Moved from end-the-full-check-with-a-verdict

- [ ] 32.1 {needs: orchestrator} Read `~/loops/logs/prepush-<sha>.verdict` of the next RESHER main after the landing; it is not `lost`. {no-behavior: a live check} {tier: mechanical} (from end-the-full-check-with-a-verdict 3.1)
- [ ] 32.2 {needs: orchestrator} Measure the peak memory and seconds of Credo on the check host. {no-behavior: a measurement} {tier: mechanical} (from end-the-full-check-with-a-verdict 3.2)

## 33. Moved from keep-rehearsal-runs-out-of-the-loop-database

- [ ] 33.1 After the deploy, run `mix lagrange.loop gc --rehearsals --dry-run`, then `mix lagrange.loop gc --rehearsals`, in the loop's checkout on each host account. Verify the dry run names 118 task runs on `dev1` and a second run prints "no rehearsal rows to remove". {person: person/005-remove-the-rehearsal-rows-on-each-host.md} {tokens: 5000} {no-behavior: a run on the host; the logic is graded by 2.1} {tier: standard} (from keep-rehearsal-runs-out-of-the-loop-database 4.1)

## 34. Moved from key-each-openspec-check-on-the-paths-it-reads

- [ ] 34.1 {no-behavior: measurement} In the week after 1.2 reaches the trains, compare the median `openspec.check` time of the train logs with the 180.5 s baseline and record it in `docs/agents/measurements.md` as `MEASURED`. {tokens: 8000} {tier: standard} (from key-each-openspec-check-on-the-paths-it-reads 2.1)

## 35. Moved from record-the-verdict-of-a-routed-gate-run

- [ ] 35.1 Products raise the pin; the loop host takes the loop's Lagrange version on its next converge. Verify: a heavy-queue prepush routed to check-178 from the RESHER staging worktree. Oracle: `verdicts.jsonl` gains an `ok` row for the tree with `"seat":"check-178"` and the watch lifts its staging hold without a local prepush. {tokens: 5000} (from record-the-verdict-of-a-routed-gate-run 2.1)

## 36. Moved from replace-a-full-test-server-no-run-uses

- [ ] 36.1 {no-behavior: a reading on the host} Once the kit is on `main` and the hosts' seats use it, read on 178 that no run's log since then holds `53100` or `did not accept connections within 60 s` for `lagrange-test-pg` without a replacement line after it. {tokens: 5000} {tier: gate} (from replace-a-full-test-server-no-run-uses 2.1)

## 37. Moved from size-local-gate-slots-by-measured-peak

- [ ] 37.1 {no-behavior: measurement} After 2.1, on the developer Mac run two `mix precommit --all` in two worktrees started 10 s apart, three times, with and without `GATEHOUSE_GATE_SLOT_GIB=6`; oracle: the second run's wait for a slot falls from about the first run's wall time to under 5 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from size-local-gate-slots-by-measured-peak 3.1)

## 38. Moved from spend-a-gates-wall-time-on-its-idle-cores

- [ ] 38.1 After 1.3, 2.2 and 3.1, on the loop host run three prepushes of one landed head with this change and three on the base, and record per run the median CPU over wall from the step events and from journalctl, the idle-while-queued seconds, the step's wall against its bound, the share of lanes within the prediction factor, and a lane's peak memory into the `unit:lane` baseline row, `MEASURED <date>`, in design.md, Measurements and `docs/agents/measurements.md`. Set `tests: [targets:]` in `.gatehouse.exs` to the figures the owner chose for Open Questions 1 to 3, 5 and 7. Verify the rows and the settings exist. {no-behavior: measurement and settings} {tokens: 30000} {tier: standard} (from spend-a-gates-wall-time-on-its-idle-cores 7.1)

## 39. Moved from start-and-hand-back-a-lane-by-command

- [ ] 39.1 After the next orchestrated run of at least five lanes, count from the lane reports how many lanes ended with no hand-back in the final message and how many were resumed only for a report, and record both in the design's Measurements section with `MEASURED <date>`. {tokens: 20000} {tier: standard} (from start-and-hand-back-a-lane-by-command 3.2)
  {no-behavior: measurement only}

## 40. Moved from start-every-agent-turn-ready-to-work

- [ ] 40.1 Converge role `loop_host` on 178 and check each pool user has `/run/user/UID/docker.sock`. {tokens: 5000} {tier: deep} (from start-every-agent-turn-ready-to-work 2.1)

## 41. Moved from turn-busy-wait-off-in-every-agent-vm

- [ ] 41.1 After this change and `set-the-vm-scheduler-flags-through-the-host-role` land, read `mix gatehouse.heavy status`'s `vms:` line from an unsandboxed shell on the Mac at a one-minute load of 50 or more, and on the loop host at a load within 20% of 128, with each VM's start command, and `vmstat` context switches a second on the loop host. Record both as `MEASURED <date>` in design.md, Evidence, in `docs/measurements/2026.md` and in `docs/agents/measurements.md`, with the census's own time on each seat against the 200 ms budget. This replaces task 2.2 of `bound-the-schedulers-of-gate-and-test-vms`: tick that task with a line naming this record. Verify every VM an agent session or a loop unit started carries `sbwt none`, and the loop host reads fewer than the 300k switches a second of 2026-11-14. {no-behavior: a measurement on the hosts} {tokens: 10000} {tier: standard} (from turn-busy-wait-off-in-every-agent-vm 3.1)

## 42. Moved from weigh-the-session-spend-by-token-price

- [ ] 42.1 Seven days after the change runs on the server loop, measure on the server loop store, over coder sessions that closed their task: the weighted tokens per call (p50, p90), tool calls per session (p50, p90, max), and the share of turns halted with kind `total` and of those continued. Record it in `docs/agents/measurements.md` as `MEASURED <date>` naming this change's design. If the per-call p90 moved more than a quarter from 10.5k, or a closed session reached 0.8 of the wall, write a change that re-derives `session_spend` and `change_spend` (design Risks). Verify the record exists with its query. {no-behavior: measurement; no logic} {tier: standard} (from weigh-the-session-spend-by-token-price 4.1)

## 43. Moved from stop-the-nightly-whole-proof-and-the-lock-refresh

- [ ] 43.1 `mix openspec.check` clean and one lane-gate precommit green; converge 178 and check `systemctl --user list-timers` of the gate account names neither timer. {tokens: 5000} {no-behavior: gate runs; no logic} {tier: gate} (from stop-the-nightly-whole-proof-and-the-lock-refresh 2.1)

## 44. Moved from build-only-the-products-a-host-declares-in-the-canary

- [ ] 44.1 {person: person/006-declare-the-canary-products-of-dev1.md} In `dev-server-host`'s `loop.yml` add `lagrange_loop_canary_products` for dev1, converge, and read one prepush: Axonn prints `not on this host`, no `Host key verification failed` appears, and each declared product prints its own line. Verify: the prepush log. {no-behavior: a recorded run on the real host; the logic is graded by 1.1 to 2.2} {tier: standard} (from build-only-the-products-a-host-declares-in-the-canary 3.1)

## 45. Moved from check-drift-against-the-tree-it-read

- [ ] 45.1 `mix precommit` and `mix openspec.check` green; a staging deploy ends `ok drift` or `warn drift` with exit 0. (from check-drift-against-the-tree-it-read 3.1)

## 46. Moved from serve-the-edge-without-owning-the-host

- [ ] 46.1 Person task `person/015-confirm-the-static-site-row.md`: the host owner reads the hand-made static site file on dev1, confirms the row (`name`, `domains`, `root`, `encode`, `header_remove`, `adopt: true`) in the product inventory, and runs the converge. {no-behavior: a decision and a recorded run on a real host} {tier: standard} (from serve-the-edge-without-owning-the-host 4.5)

## 47. Moved from steady-the-load-flakes-seen-on-1126

- [ ] 47.1 {no-behavior: measurement} After landing, read the next two full Lagrange prepush logs on 217 for alone reruns of these files. Verify none of the five reruns alone; record a `prompt_names_step_test.exs` failure text if one appears. {tier: standard} (from steady-the-load-flakes-seen-on-1126 1.2)

## 48. Moved from prepare-a-products-browser-tier-on-a-loop-host

- [ ] 48.1 {person: person/007-converge-the-browser-tier-on-the-dev-server.md} Add `assets: assets` to the RESHER row, converge the dev server, run RESHER's `mix prepush` browser tier as `dev1`, and record the result as `MEASURED`. {no-behavior: a reading on the real host; the logic is graded by 1.1 to 2.2} {tier: standard} (from prepare-a-products-browser-tier-on-a-loop-host 3.1)

## 49. The heavy runs of the gate tasks, once for all

- [ ] 49.1 On the check host run one `mix gatehouse.step affected`, the whole suites of `lagrange_kernel`, `lagrange_host`, `gatehouse_openspec` and `lagrange_hosting`, one `mix prepush` of `main`, one `mix gatehouse.handback` on a lane there, and one whole `lagrange-lane-gate lagrange precommit` (on 2026-12-29 it stopped at `readonly`, silent past 900 s while it replayed 298 archives at load 116). Record each result and its tree here, and give every red that `main` did not have on 2026-12-29 a fix lane. {no-behavior: gate runs; no logic} {tier: gate}

## 50. Moved from back-up-tenant-databases-off-the-platform-host

- [ ] 50.1 {needs: host axonn-prod, host loop-217} Apply the host steps below; this change applies none of them. {no-behavior: host steps} (from back-up-tenant-databases-off-the-platform-host 4.1)

## 51. Moved from bound-check-and-build-disk-on-product-hosts

- [ ] 51.1 {needs: host axonn-prod} Apply the host steps below; this change applies none of them. {no-behavior: host steps} {tier: standard} (from bound-check-and-build-disk-on-product-hosts 4.1)

## 52. Moved from catch-dependency-drift-on-main-each-night

- [ ] 52.1 {person: person/008-converge-and-read-the-first-night.md} Converge the dev server, read the first night's `journalctl --user -u lagrange-deps-drift` and `git -C <mirror> branch --list 'lane/deps-*'`, and record the run's duration and candidates as `MEASURED` in design.md. {no-behavior: a recorded run on the real host; the logic is graded by 2.1 and 3.1} {tier: standard} (from catch-dependency-drift-on-main-each-night 3.2)
- [ ] 52.2 Count the 2026-11-19 prepush verdicts that failed at `deps.audit` on lanes whose diff touched no lockfile, and after two weeks the same count and the advisory-to-lane hours, and record them as `MEASURED` in proposal.md's Metric and a row in `docs/agents/measurements.md`. {no-behavior: a measurement} {tokens: 8000} {tier: standard} (from catch-dependency-drift-on-main-each-night 4.1)

## 53. Moved from check-docker-before-the-docker-tier

- [ ] 53.1 {person: person/009-on-a-machine-with-docker-desktop.md} On a machine with Docker Desktop running, run the gate with a due Docker lane and record the check's wall as `MEASURED` in the design. Verify it is under 1 s. {no-behavior: a recorded run on a real machine; the logic is graded by 1.1} {tier: standard} (from check-docker-before-the-docker-tier 1.3)

## 54. Moved from cut-the-loop-hosts-cpu-overhead-found-on-1212

- [ ] 54.1 {no-behavior: a measurement} On 178, split the 2.7 cores of `gate`'s ssh session scopes between lane-gate entries that were refused and entries that ran, from one hour of `lane-gate-REPO-seats.log` and the session scopes' `cpu.stat`. Record the result as MEASURED in `docs/measurements/2026.md`, and draft proposal 4 if the refusals hold more than 0.5 cores. {tokens: 10000} {tier: mechanical} (from cut-the-loop-hosts-cpu-overhead-found-on-1212 3.1)
- [ ] 54.2 {no-behavior: a measurement} Profile the `lagrange` loop watch (0.96 cores) and one steward pass (218 CPU s): reductions per process over 60 s. Record the top 5 processes as MEASURED and put the fix in `cut-the-orchestrators-load-found-on-1122` or a new change. {tokens: 15000} {tier: mechanical} (from cut-the-loop-hosts-cpu-overhead-found-on-1212 3.2)
- [ ] 54.3 {needs: person} {no-behavior: a converge and a measurement} After landing, the orchestrator converges 178. Then rerun the 21-minute sampler of `docs/measurements/2026.md`, "Where the CPU of loop host 178 goes", and record the guard class under 0.5 cores, no `beam.smp` in a `run-r*.scope` of `gate`'s `app.slice`, and the busy cores outside tests. {tokens: 8000} {tier: mechanical} (from cut-the-loop-hosts-cpu-overhead-found-on-1212 4.2)

## 55. Moved from declare-the-git-primary-and-guard-its-forward-targets

- [ ] 55.1 {needs: person} {no-behavior: a converge and a switch on real hosts} After landing: in the fleet's host repository converge 178 and 130 on this Lagrange, in either order, then run `mix host.fleet primary check-host-178` (its fleet name) as `usage-rules/hosts.md`, "The git primary of a fleet", says; name `lagrange_trainq_account` in both host repositories. Verify a push from a loop on 178 lands on 178 and reaches 130, and a push to 130's mirror is refused naming 178. {tokens: 5000} (from declare-the-git-primary-and-guard-its-forward-targets 5.2)

## 56. Moved from end-a-lane-gate-run-when-its-client-hangs-up

- [ ] 56.1 {no-behavior: a reproduction; its result edits design.md and docs/agents/measurements.md} With one lane-gate seat of `lagrange` free on dev1, start `ssh dev1@130.17.17.61 lagrange-lane-gate lagrange < BUNDLE` from the Mac with a bundle of the current base (`Gatehouse.GateSlot.Offload.bundle/2`), wait for the seat line, then kill the local `ssh` with SIGKILL. 60 s later read on dev1: `ps -o pid,ppid,comm` of the entry and its ancestors, `systemctl --user show -p ActiveState,SubState lagrange-lane-gate-lagrange-N`, whether the account's shell `exec`s the command (an intermediate shell in the chain or not), and `sshd -T | grep -i clientalive`. Record each as `MEASURED <date>` in design.md, Measurements, and in `docs/agents/measurements.md`, then stop the unit by hand. Verify the reading names the entry's parent pid after the kill and the unit's state, and confirms or corrects the chain in design.md, Context; a correction edits D2 before task 2.2. {tokens: 15000} {tier: standard} (from end-a-lane-gate-run-when-its-client-hangs-up 1.1)
- [ ] 56.2 {no-behavior: a measurement that sets defaults} Read the durations of green lane-gate precommits and heavy runs on dev1: the `prepush` and `step:*` rows of dev1's seat history (`Gatehouse.HeavyRun.Seat.history_path/0` of the account), and time three `lagrange-lane-gate lagrange` precommits of the base at a one-minute load under the floor. Record each as `MEASURED <date>` in design.md and `docs/agents/measurements.md`. Set the D5 defaults to three times the longest green run of each kind, rounded up to 10 minutes and at least 1800 s, in design.md D5, Open Question 1 and the spec's `deployment/FR-448/S2`, before task 2.7. Verify the table in D5 cites the measured rows. {tokens: 15000} {tier: standard} (from end-a-lane-gate-run-when-its-client-hangs-up 1.2)
- [ ] 56.3 {person: person/010-converge-dev1-lane-gate.md} {no-behavior: host wiring graded by the tests of 2.x} After 2.7 and 3.2, converge dev1. Then repeat 1.1: start a lane-gate precommit from the Mac, kill the `ssh` after the seat line, and read the time until the seat's lock is gone; start one again, kill it, and send the same tree within the orphan time and read that it attaches. Record both as `MEASURED <date>` in design.md and `docs/agents/measurements.md`. Verify the first seat is free within the orphan time plus 10 s, the attached run exits with the run's status, and `lane-gate-lagrange.env` holds the wall times. {tokens: 20000} {tier: standard} (from end-a-lane-gate-run-when-its-client-hangs-up 4.1)

## 57. Moved from end-a-runs-processes-and-locks-with-it

- [ ] 57.1 {no-behavior: record} After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, the count on 178 over 7 days of `lagrange-task-gate-*` scopes whose run unit is gone and of `take.lock` waits past 10 minutes; target 0 each. {tokens: 5000} {tier: mechanical} (from end-a-runs-processes-and-locks-with-it 3.1)

## 58. Moved from free-finished-loops-and-report-gc-truthfully

- [ ] 58.1 After the deploy, run `gc --dry-run` and `gc` on the loop host and record the disk freed and any `could not remove` lines against the proposal's Metric, with `MEASURED <date>`. {no-behavior: a measurement} {tier: standard} (from free-finished-loops-and-report-gc-truthfully 2.2)

## 59. Moved from give-the-host-facts-one-home

- [ ] 59.1 Regenerate a product's site and converge staging; verify `changed=0` on the second run. (from give-the-host-facts-one-home 1.2)

## 60. Moved from give-the-loop-host-a-rehearsal-seat

- [ ] 60.1 {needs: host 178} {no-behavior: a converge} Set `lagrange_loop_rehearsal: present` in 178's inventory and run, as admin@178 with sudo, `mix host.converge --host 178 --tags rehearsal_seat` twice; the second reports `changed=0`. {tokens: 5000} {tier: mechanical} (from give-the-loop-host-a-rehearsal-seat 2.2)

## 61. Moved from hand-the-heavy-seat-on-when-a-run-goes-idle

- [ ] 61.1 {no-behavior: measurement} After 1.1 reaches the check host, read the queue waits of runs queued behind a full Axonn prepush, before and after. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from hand-the-heavy-seat-on-when-a-run-goes-idle 2.1)

## 62. Moved from judge-a-refused-task-commit-by-its-cause

- [ ] 62.1 After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, over 7 days on the loop host: refused commits by cause (`git_lock`, machine kinds, agent steps, person), the `subject:` asks left, and the share of `closed` events with `differs`, with the paths. Oracle: a refused commit parked with `subject:` whose output names a step fails the record. {tokens: 5000} {no-behavior: record} {tier: standard} (from judge-a-refused-task-commit-by-its-cause 3.2)

## 63. Moved from keep-a-hosts-workspace-under-a-ceiling

- [ ] 63.1 After a converge of the loop host and one day of runs, record worktree plus temporary space and free disk under this task with `MEASURED <date>`, and again after 7 days, against the targets of the proposal. {no-behavior: a measurement} {tier: standard} (from keep-a-hosts-workspace-under-a-ceiling 4.1)

## 64. Moved from keep-machine-records-in-day-partitions-and-rollups

- [ ] 64.1 {no-behavior: measurement} After 4.1, with the dev server and the developer Mac reporting for a day, record bytes per source per day for each tier and the time of a 30-day `series/4` read as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from keep-machine-records-in-day-partitions-and-rollups 5.1)

## 65. Moved from land-green-lanes-in-host-trains

- [ ] 65.1 Before 1.1 lands, count from the mirror's `forward.log` and the verdict stream the `main` commits forwarded in the week before with no passed prepush row of their tree, and from the land log the minutes from a branch's first queue entry to its landing; record both under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the commands are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} (from land-green-lanes-in-host-trains 4.1)
  Open, the data is missing: MEASURED 2026-11-20 on loop host dev1 (read only, about 10:20Z, load 25).
  - Forward: neither `/srv/git/lagrange.git` nor `/srv/git/resher.git` has a `post-receive` hook or a `forward.log` (`ls /srv/git/<repo>.git /srv/git/<repo>.git/hooks`), so the mirrors forwarded no commit and "forwarded with no passed prepush row" has no data. The nearest figure: of the first-parent `main` commits dated since 2026-11-13T10:00Z (`git -C /srv/git/<repo>.git log --first-parent --since=2026-11-13T10:00Z --format=%H main`), Lagrange 405 of 421 and RESHER 62 of 66 have no passed prepush of their tree. Passed means a `/home/dev1/loops/logs/prepush-<sha8>.exit` holding 0, or a `verdict` row of gate `prepush` with status `green` or `ok` in `/var/lib/lagrange/verdicts/stream.jsonl`, matched by `git rev-parse <sha>^{tree}` in the mirror. The mirrors keep no reflog, so commits are taken by commit date, not push time, and each commit inside a pushed range counts. The verdict stream starts 2026-11-19T17:34Z, so the week before is in the logs only. The mirror's `green` is `a3afd98a1` against `main` `73c149197` for Lagrange, and equals `main` (`7430d1fb`) for RESHER.
  - Landing minutes: the land logs `/home/dev1/loops/<repo>/.git/lagrange/land/log.jsonl` hold no landing. Lagrange has 17 outcomes from 2026-11-17T02:46Z to 2026-11-20T09:28Z and RESHER 3 from 2026-11-18T06:46Z to 2026-11-19T15:03Z, all `failed`: Lagrange 11 at step `owner` (the queuing process was gone), 5 at `gate`, 1 at `conflict`; RESHER 2 at `gate`, 1 at `owner`. An outcome carries no queue-entry time either (the entry's `queued` lives only in its `queue/` file, removed with it), so no median or max exists until the lander lands an entry and the log keeps that time.

## 66. Moved from lift-holds-and-restart-failed-loops-on-their-own

- [ ] 66.1 Before 1.1 lands, count on the RESHER and Lagrange watches the active same-ask holds with fewer than 3 waiting runs and the failed loops of class `env`, `load` or `harness` of the last 7 days, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} (from lift-holds-and-restart-failed-loops-on-their-own 3.1)

## 67. Moved from prepare-a-checkout-without-waiting-for-a-seat

- [ ] 67.1 {probe} {no-behavior: a measurement} After landing and a converge of 178's loop_host role, run `mix lagrange.loop prepared --days 2` in the RESHER loop on 178 and write the `Probe-result:` note here. Verify: wall median under 60 s, 90th percentile under 180 s, `without a mix command` equal to the count. {tokens: 3000} {tier: standard} (from prepare-a-checkout-without-waiting-for-a-seat 3.2)

## 68. Moved from prepare-every-asset-directory-on-the-lane-gate

- [ ] 68.1 Converge the CI host and run a product prepush through its lane gate. {no-behavior: a person step} Verify: the preflight no longer reports a missing `node_modules`. {tokens: 5000} {tier: standard} (from prepare-every-asset-directory-on-the-lane-gate 4.1)

## 69. Moved from raise-a-consumers-pin-after-a-green-platform-main

- [ ] 69.1 {orchestrator: pin the host repository's Lagrange dependency by `lagrange_source(git: URL, ref: SHA)` with a lock line at the dev server's `green`, in the host repository, and mark it in the estate} After 2.1 lands, give the host repository the pin form of `platform/FR-271`, so its converge runs a locked Lagrange and its pin is reported and raised like any consumer's. Verify `mix lagrange.loop status` in a checkout of the host repository, or the estate check, names its pin and lag. {tokens: 15000} {tier: deep} (from raise-a-consumers-pin-after-a-green-platform-main 4.1)

## 70. Moved from record-test-durations-with-the-host-load

- [ ] 70.1 {no-behavior: measurement} On the Mac and on the dev1 seat, run `mix gatehouse.durations` and record the ten slowest rows, and read the start line and the `CPU over wall` line of the last full `affected` step; write them with `MEASURED <date>` and the load in `docs/agents/measurements.md`. Verify the rows are there. {tokens: 10000} {tier: standard} (from record-test-durations-with-the-host-load 0.1)
- [ ] 70.2 {no-behavior: measurement} After 2.1 reaches the dev1 seat, read three full `affected` steps: predicted work against `CPU over wall` times wall, and `mix gatehouse.durations --loaded`. Record them `MEASURED <date>` in `docs/agents/measurements.md` beside 0.1 and compare with proposal.md, Metric. {tokens: 15000} {tier: standard} (from record-test-durations-with-the-host-load 4.2)

## 71. Moved from refresh-dependencies-on-each-advisory-from-a-warm-registry

- [ ] 71.1 Before 2.1 lands, count the host `mix deps.get` failures on the network over the 7 days before from the lane gate and setup logs, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} (from refresh-dependencies-on-each-advisory-from-a-warm-registry 3.1)

## 72. Moved from refuse-loop-settings-the-loop-cannot-read

- [ ] 72.1 {no-behavior: a converge} {needs: host 178} Converge `loop_host` on 178 and read `lagrange-settings-check` in `/srv/git/resher.git`; push a refused `.gatehouse.exs` to a scratch branch of `main` on a test mirror and read the refusal. {tokens: 5000} {tier: mechanical} (from refuse-loop-settings-the-loop-cannot-read 2.2)

## 73. Moved from rehearse-in-a-scratch-mix-project

- [ ] 73.1 After 20 rehearsal turns on a tree that holds this change, record in design.md, `## Evidence`, with `MEASURED <date>`, how many ended `partial` or named a missing Mix project, target 0. Oracle: one such turn fails the record. {tokens: 5000} {no-behavior: record} {tier: standard} (from rehearse-in-a-scratch-mix-project 2.2)

## 74. Moved from relieve-the-loop-host-under-load

- [ ] 74.1 {needs: person} {no-behavior: a converge} After landing, converge 178 and 130 (`loop_host`, `toolchain`), so 178's entry knows `--fallback` and each account's `lane-run.env` lists both hosts; then measure 178's load net of steal and 130's CPU for a day in `docs/agents/measurements.md`. {tokens: 5000} {tier: mechanical} (from relieve-the-loop-host-under-load 4.2)

## 75. Moved from retry-machine-faults-without-a-person

- [ ] 75.1 {no-behavior: a measurement} A week after the deploy, count on RESHER the machine-fault asks answered by hand per day and the orphan waiting runs, and record them in design.md, `## Evidence`, with `MEASURED <date>`. {tokens: 5000} {tier: standard} (from retry-machine-faults-without-a-person 3.1)

## 76. Moved from send-a-gate-to-a-fallback-host-and-start-product-first

- [ ] 76.1 {needs: person} After landing, the orchestrator adds 130's check row with `fallback: true` to the estate's fleet file, names it in 178's `checks`, and converges 178 and 130 (`lagrange_loop_fallback_cpu_max_pct` 85 and `lagrange_loop_mix_cpu_ceil_pct` 80 are the role's defaults). {no-behavior: a converge} {tier: mechanical} (from send-a-gate-to-a-fallback-host-and-start-product-first 4.2)

## 77. Moved from share-one-deps-per-lock

- [ ] 77.1 Measure a lane's start time and bytes written with the cache present, as gate, from `launch.sh`, and add the MEASURED rows to the proposal. {tokens: 5000} {tier: deep} (from share-one-deps-per-lock 4.1)

## 78. Moved from shorten-the-writer-chain-before-the-suites

- [ ] 78.1 {no-behavior: measurement; its result edits proposal.md Metric} On the Mac at a load under 12 and from the dev1 ledger, time the two parts of today's `packages compile alone`: the six `mix compile --warnings-as-errors` runs and `Ops.Starter.check/1` (run `mix gatehouse.step "packages compile alone"` with the step's output timestamps, three runs). Record both with `MEASURED <date>` in `docs/agents/measurements.md` and restate the expected saving in proposal.md, Metric. Verify the rows and the restated line are there. {tokens: 15000} (from shorten-the-writer-chain-before-the-suites 1.1)
- [ ] 78.2 {no-behavior: measurement; its result edits proposal.md Metric} From the dev1 prepush logs of the last 7 days (`~/loops/logs/prepush-*.log`, read only), record per Lagrange run whether `gettext` checked any package, its seconds, and the seconds from its end to the first lane's start. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the row names every run the logs hold. {tokens: 10000} {tier: standard} (from shorten-the-writer-chain-before-the-suites 1.2)
- [ ] 78.3 {no-behavior: measurement} After 3.1 reaches the dev1 seat, read three prepush runs: `compile` end to `affected` start, and the `starter` step's time. Record them `MEASURED <date>` beside 1.1 and compare with proposal.md, Metric. {tokens: 10000} {tier: standard} (from shorten-the-writer-chain-before-the-suites 5.1)
- [ ] 78.4 {no-behavior: measurement} After 4.1 reaches the dev1 seat, read 5 prepush runs where `gettext` checks packages: its seconds and the seconds from its end to the first lane's start. Record them `MEASURED <date>` beside 1.2 and compare with proposal.md, Metric. Verify the row is there. {tokens: 8000} {tier: standard} (from shorten-the-writer-chain-before-the-suites 5.2)

## 79. Moved from split-the-machine-global-files-by-the-lane-table

- [ ] 79.1 {no-behavior: measurement} After 2.1, read two full Axonn prepush logs on the 217 check host before (hosting-1125d, hosting-1125i) and two after: the machine-global span, the longest lane against the others' mean, and the step's wall time. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 15000} {tier: standard} (from split-the-machine-global-files-by-the-lane-table 3.1)

## 80. Moved from start-the-long-poles-first

- [ ] 80.1 {no-behavior: measurement} After 2.2 reaches the dev1 seat, read two full `affected` steps before (`prepush-7ae68a9f`, `prepush-939c62e1`) and two after: the start offset of the three longest items from the progress ticks, the step's wall time and the most items at once. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. Verify the rows are there and compare with proposal.md, Metric. {tokens: 15000} {tier: standard} (from start-the-long-poles-first 3.1)

## 81. Moved from steward-the-loop-host-by-a-written-policy

- [ ] 81.1 After 3.1, run the steward in shadow on staging for seven days and record under this task the actions it would have taken, the escalations and the untouched share, `MEASURED <date>`. {no-behavior: a measurement} (from steward-the-loop-host-by-a-written-policy 3.2)
- [ ] 81.2 {no-behavior: measurement} After 5.2 has run for seven days, record the first week's wakes per day and tokens per wake as `MEASURED <date>` in `docs/agents/measurements.md` and here, and set the first floor in the policy from it. (from steward-the-loop-host-by-a-written-policy 5.3)

## 82. Moved from stop-waiting-inside-a-coder-turn

- [ ] 82.1 A week after the release reaches dev1, run `mix lagrange.loop metrics --days 7` there and record `wait`, `tools/msg` and `cache/task` against the proposal's Metric and its first-pass guardrail in `docs/agents/measurements.md` with `MEASURED <date>`. {no-behavior: measurement only} {tokens: 10000} {tier: standard} (from stop-waiting-inside-a-coder-turn 4.1)

## 83. Moved from validate-the-edge-environment-before-writing-it

- [ ] 83.1 Converge staging; verify `changed=0` on the second run. (from validate-the-edge-environment-before-writing-it 1.2)

## 84. Moved from bound-the-mirror-forward-log

- [ ] 84.1 {needs: host dev2} {no-behavior: a measurement} After the converge on 130, push once to `/srv/git/lagrange.git` and record the sizes of `forward.log` and `forward.log.1` and the host disk use in this task, against 4.2 GB and 97%. {tokens: 5000} {tier: standard} (from bound-the-mirror-forward-log 2.2)

## 85. Moved from put-the-loops-first-on-the-host-cpu

- [ ] 85.1 {needs: host 178} After 178 converges, read `systemctl show -p CPUWeight user-1000.slice`, `systemctl --user show -p CPUWeight loop.slice` and `-p Slice` of each `lagrange-loop-*.service` as `gate`, and record MEASURED in proposal.md with the seconds of a loop's boot build at load over the cores. {no-behavior: a measurement} {tokens: 4000} {tier: mechanical} (from put-the-loops-first-on-the-host-cpu 3.2)

## 86. Moved from prove-and-stage-a-products-main-on-the-platform

- [ ] 86.1 After 2.1, set the RESHER row's deploy command and `prepush: true` on staging, converge, and record under this task the first automatic RESHER staging deploy with its commit and duration, `MEASURED <date>`. {no-behavior: host configuration and a measurement} {tier: standard} (from prove-and-stage-a-products-main-on-the-platform 2.2)

## 87. Moved from rerun-an-overload-red-only-where-load-can-change-it

- [ ] 87.1 {no-behavior: measurement} After 2.1 and 2.2 reach dev1, count over the first 30 Lagrange suite runs, as task 1.1 does: overload reruns of `affected`, their seconds, and the reds not rerun because a test failed alone. Record them with `MEASURED <date>` beside 1.1 and compare them with proposal.md, Metric. Verify the row is there. {tokens: 10000} {tier: standard} (from rerun-an-overload-red-only-where-load-can-change-it 3.1)

## 88. Moved from run-the-gate-steps-beside-the-suites

- [ ] 88.1 {no-behavior: measurement} Run `mix prepush` on the loop host at a commit that carries this change and record the wall time against 1663 s (`affected` 999 s); oracle: the total falls by about the time of the steps now beside the suites and the printed step order, exit code and `_build/prepush.passed` row are unchanged. {tier: standard} (from run-the-gate-steps-beside-the-suites 4.1)
  Open: UNMEASURED. The brief forbids a local `mix prepush`, and the loop host run follows the commit.

## 89. Moved from run-the-read-only-gate-steps-side-by-side

- [ ] 89.1 {no-behavior: measurement} Run `mix prepush` on the loop host at a commit that carries this change and record the wall time against 1663 s; oracle: the total falls and the step order, exit code and `_build/prepush.passed` row are unchanged. {tier: standard} (from run-the-read-only-gate-steps-side-by-side 3.2)
  Open: UNMEASURED. A local `mix prepush` is not run.

## 90. Moved from stop-unstartable-test-lanes-and-compile-each-directory-once

- [ ] 90.1 {no-behavior: measurement} After 1.1, 2.1 and 3.1 reach the Mac, read the next red or warned `affected` step: the admission wait of its `not_started` lanes, its second setup and its first setup; oracle: each held-back lane under 1 s, second setup 0 s of compile, first setup below its serial floor; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from stop-unstartable-test-lanes-and-compile-each-directory-once 4.1)

## 91. Moved from watch-the-platform-from-a-console-app

- [ ] 91.1 {no-behavior: measurement} After 4.1, with the dev server and the developer Mac reporting, record the Machines first paint, a 30-day chart read and the gate verdict to row lag as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} (from watch-the-platform-from-a-console-app 5.1)

## 92. Moved from batch-the-tasks-that-need-a-signed-in-cli

- [ ] 92.1 {person: person/011-on-a-machine-with-the-cli.md} On a machine with the CLI signed out and then signed in, run `mix lagrange.loop doctor` and record both outputs and their wall time as `MEASURED` in the design. Verify the signed-out run exits non-zero and the signed-in run exits 0. {no-behavior: a recorded run on a real machine; the logic is graded by 1.1} {tier: standard} (from batch-the-tasks-that-need-a-signed-in-cli 1.3)

## 93. Moved from carry-a-lanes-landing-fields-in-its-hand-back-record

- [ ] 93.1 {no-behavior: measurement} After 1.1 is on main and lanes use it, compare three days of queue entries with their lanes' records; record the count of entries queued by hand from a filled record with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify the count is 0 (proposal.md, Metric). {tokens: 8000} {tier: standard} (from carry-a-lanes-landing-fields-in-its-hand-back-record 2.1)

## 94. Moved from decode-the-events-once-per-seat-report

- [ ] 94.1 After it lands on dev1, record in `docs/agents/measurements.md` as MEASURED: the wall time of `mix gatehouse.heavy seat` on dev1 against the baseline of design.md, Evidence, and the spacing of route lines in one waiting ticket's queue log. Verify the row names the host, the date and both figures. {tokens: 5000} {no-behavior: a measurement; the logic is graded by 1.1} {tier: standard} (from decode-the-events-once-per-seat-report 2.2)

## 95. Moved from describe-the-host-fleet-in-one-file

- [ ] 95.1 {person: person/012-from-dev-server-host-run-mix.md} From `dev-server-host`, run `mix host.fleet add` for 130, 178 and 217 in that order, then drop the hand `forward`/`forward_key` rows and hand keys from the three host repositories and converge each twice. Verify a push to 130's lagrange mirror reaches 178 and 217 and the second converges change nothing. {no-behavior: a recorded run on real hosts; the logic is graded by 1.1 to 1.4} {tier: standard} (from describe-the-host-fleet-in-one-file 2.1)

## 96. Moved from fix-three-loop-host-silences-found-on-1119

- [ ] 96.1 After 3.2, time one watch tick with the three items enabled on a fixture host with the dev server's mirror cloned, and record the cost of the `host_behind` reads under design "Load and time budget" with `MEASURED <date>` and a line in `docs/agents/measurements.md`. Verify the line names the mirror size and the tick time. {no-behavior: a measurement} {tokens: 20000} {tier: standard} (from fix-three-loop-host-silences-found-on-1119 4.1)
- [ ] 96.2 A week after the deploy to the dev server, read its store and marker against the proposal's Metric and record the figures with `MEASURED <date>`. {no-behavior: a measurement} {tokens: 10000} {tier: standard} (from fix-three-loop-host-silences-found-on-1119 4.3)

## 97. Moved from give-every-failed-loop-a-retry-or-a-question

- [ ] 97.1 Before 1.1 lands, count the failed loops of the 7 days before on the RESHER and Lagrange watches by class and by what followed (retry, item, nothing), and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} (from give-every-failed-loop-a-retry-or-a-question 3.1)

## 98. Moved from raise-an-item-when-running-loops-commit-nothing

- [ ] 98.1 Before 1.1 lands, count from the loop stores of the RESHER and Lagrange watches on the loop host the hours from 2026-11-12 to 2026-11-19 in which a loop ran and no task commit landed, and the task starts and edited turns in them. Record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} (from raise-an-item-when-running-loops-commit-nothing 3.1)

## 99. Moved from route-heavy-runs-to-every-check-host-of-the-fleet

- [ ] 99.1 {person: person/013-after-1-2-and-2-2.md} After 1.2 and 2.2 and the fleet's task 2.1, add the workstation row, run `mix host.fleet seats` on the workstation, then a lane precommit while 130 runs loops. Verify the route line names 178 and the run goes there. {no-behavior: a recorded run; the logic is graded by 1.1 to 2.2} {tier: standard} (from route-heavy-runs-to-every-check-host-of-the-fleet 3.1)

## 100. Moved from size-the-loop-database-by-its-run-units

- [ ] 100.1 After 1.1, render the role on dev1's rows with `--check` and record the old figure (48, override 160) and the new one in `docs/agents/measurements.md` as `MEASURED <date>`, with the count of live run and answer units read the same hour. Verify: the figures and the command are written under this task. {tokens: 10000} {no-behavior: a measurement} {tier: standard} (from size-the-loop-database-by-its-run-units 4.1)
  Measured 2026-11-25 11:00 UTC by lane livefix-1125, box left open: old 64 (48 when written), override 160, new 80; 6 run units and 0 answer units live, 21 sessions. Command: `priv/bin/render.sh` of `lagrange_loop_db_conn_limit` over the databases defaults and dev1's live rows. The `--check` converge of the inventory's own rows is the orchestrator's; a lane runs no converge.

## 101. Moved from supersede-queued-ancestors-and-lift-holds-when-their-cause-lands

- [ ] 101.1 {no-behavior: measurement} After 1.2 is on main and the lander runs trains, count over three days the `superseded`, `merged` and `unheld` records by author, beside design.md, Evidence, with `MEASURED <date>` in `docs/agents/measurements.md`. Verify no hand supersede of a `descendant` or `merged` entry (proposal.md, Metric). {tokens: 8000} {tier: standard} (from supersede-queued-ancestors-and-lift-holds-when-their-cause-lands 2.1)

## 102. Moved from free-the-slots-parked-loops-hold

- [ ] 102.1 After the deploy, record on the loop host for one day the live loop rows with no worktree counted toward the limit and the slot-minutes held by parked loops against the proposal's Metric, with `MEASURED <date>` and a row in `docs/agents/measurements.md`. {no-behavior: a measurement} {tier: standard} (from free-the-slots-parked-loops-hold 4.2)

## 103. Moved from keep-events-as-rows-with-one-agent-per-machine

- [ ] 103.1 On the check host run the Molecule scenario of the `observe` role with `converge` and `idempotence`, for a host with two products and a loop. Verify one unit, one env file and one source per host, and that the second converge changes nothing. {no-behavior: a recorded run; the role's play is graded by 4.1} {tier: standard} (from keep-events-as-rows-with-one-agent-per-machine 4.1)

## 104. Moved from bound-a-heavy-runs-schedulers-by-its-budget

- [ ] 104.1 After 3.1 lands and the host role converges on the check host, record MEASURED in `docs/agents/measurements.md` over 3 days of lane gate run logs: the share of prepush reds whose failing tests are all timeouts against the 7.4% baseline, the most scheduler threads of heavy test VMs at once from `ps`, and the wall time of a lone heavy prepush before and after. Verify the row names the host, the window and the counts. {no-behavior: a measurement; the logic is graded by 1.1 to 2.2} {tokens: 10000} (from bound-a-heavy-runs-schedulers-by-its-budget 3.2)

## 105. Moved from call-an-empty-resumed-turn-a-harness-fault

- [ ] 105.1 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here beside the 2026-12-02 figures. Verify: dated after the newest commit of this change, `exit 0`. {tokens: 3000} {tier: standard} (from call-an-empty-resumed-turn-a-harness-fault 2.2)

## 106. Moved from cut-red-and-harness-gate-time

- [ ] 106.1 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here, with the week's hours per class beside the figures of design.md, Evidence item 1. Verify: dated after the newest commit of this change, `exit 0`. {tokens: 3000} {tier: standard} (from cut-red-and-harness-gate-time 3.2)

## 107. Moved from forward-main-to-the-public-repository-by-fast-forward-only

- [ ] 107.1 {needs: host dev1} Before the forward key of `forward-each-mirror-as-declared` task 5.1 is installed, run `git merge-base --is-ancestor 52a94f57d main` in `/srv/git/lagrange.git` and the same for RESHER's public head in `/srv/git/resher.git`; after one week of forwards record `public_only_commits` per day and the forced updates of `main` in `forward.log` in design.md `## Evidence` as MEASURED against 408 and 0. {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from forward-main-to-the-public-repository-by-fast-forward-only 3.2)

## 108. Moved from heal-a-diverged-loop-base

- [ ] 108.1 After the loop host runs this code for a week, record each divergence with its minutes to heal against the proposal's baseline in `docs/agents/measurements.md` as MEASURED. {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from heal-a-diverged-loop-base 2.2)

## 109. Moved from queue-a-detached-lane-gate-run-instead-of-refusing-it

- [ ] 109.1 After 3.1 lands and the role converges on the check host, record MEASURED in `docs/agents/measurements.md` over a window of at least 11 hours of lane gate run directories, against the baselines in proposal.md: the exit 75 entries by gate, the queued wait per tree (median and longest), the admissions that went ahead of an earlier waiter, and the strays found and ended. Verify the row names the host, the window and the counts. {no-behavior: a measurement; the logic is graded by 1.1 to 2.1} {tokens: 10000} {tier: standard} (from queue-a-detached-lane-gate-run-instead-of-refusing-it 3.2)

## 110. Moved from review-the-platform-on-a-schedule

- [ ] 110.1 {probe} {no-behavior: a measurement} After the converge that installs the timers, run the probe of the proposal's `## Metric` on the loops host on two days and write the `Probe-result:` note here. Verify: dated after the newest commit of this change, `exit 0`. {tokens: 3000} {tier: standard} (from review-the-platform-on-a-schedule 4.2)

## 111. Moved from route-each-loop-gate-to-the-seat-that-finishes-first

- [ ] 111.1 {person: person/014-raise-the-resher-pin-and-restart-its-loop.md} After 2.1 lands, raise a product's pin of Lagrange past this change, restart its loop on dev1, and record MEASURED in `docs/agents/measurements.md`: one task gate's route line, its seat, and its wall time. Verify the row names the seat the route line chose. {no-behavior: a measurement; the logic is graded by 1.1 and 1.2} {tokens: 10000} {tier: standard} (from route-each-loop-gate-to-the-seat-that-finishes-first 3.1)

## 112. Moved from spill-a-lane-run-to-the-next-check-host

- [ ] 112.1 Converge 178 and 130 with `mix host.converge HOST --tags loop_host`; on 178 `~/.config/lagrange/lane-run.env` of each loop account names both hosts, on 130 `lane-gate-lagrange.env` holds `LANE_GATE_FALLBACK_CPU_MAX_PCT=85`. {tokens: 5000} {no-behavior: a converge} {tier: mechanical} (from spill-a-lane-run-to-the-next-check-host 3.2)

## 113. Moved from run-the-lane-guards-in-one-vm

- [ ] 113.1 On a copy of a RESHER seat clone, measure a lane commit's guards before and after (user+sys s, wall s, BEAM boots, files opened) and record them in `## Evidence` of `proposal.md`. {no-behavior: measurement} {tier: mechanical} (from run-the-lane-guards-in-one-vm 3.1)

## 114. Moved from keep-every-startable-change-running-and-alert-every-silent-stop

- [ ] 114.1 {person: person/016-converge-the-health-collector-of-130.md} On 130, decide whether the collector still has to read a check host now that the loops run on 178; if it has, converge it and verify `/run/lagrange-health` lists a `checkload-*.txt`, else record that here. {no-behavior: a host converge} {tokens: 2000} {tier: standard} (from keep-every-startable-change-running-and-alert-every-silent-stop 3.2)

## 115. Moved from keep-a-loop-driver-small

- [ ] 115.1 On 178, 20 to 40 minutes after a loop driver starts on a runtime that holds this change, read `ps -o rss=` of its `beam.smp`: under 600 MB, against 1744 to 2456 MB on 2026-12-30. {no-behavior: measurement} {tokens: 2000} {tier: mechanical} (from keep-a-loop-driver-small 1.1)

## 116. Moved from drive-a-loop-from-a-chat-within-limits

- [ ] 116.1 {needs: host 178} When a loop account next meets its limit, keep the `result` and `rate_limit_event` lines of that session as fixtures of `packages/lagrange_model_access/test/lagrange/model_access/cli/usage_limit_test.exs`, and read on the recording whether the harness retries past `no_output_deadline_ms/0`; if it does, open a change that reads the limit from the stream before the deadline. Verify: the recorded lines classify as `:quota` or `:rate_limit` with the reset time, and this task names the recording's date and the answer. {no-behavior: a recorded run} {tokens: 8000} {tier: standard} (from drive-a-loop-from-a-chat-within-limits 2.1)

## 117. Moved from speed-up-the-dev-loop

- [ ] 117.1 Land a lane that ran `mix test.tiers` for one Molecule scenario after `main` changed a role that scenario does not reach. Verify: the landing's log prints the lane's file as recorded passing. Needs a Docker-heavy run. {no-behavior: a recorded run} {tokens: 8000} {tier: standard} (from speed-up-the-dev-loop 7.3)
- [ ] 117.2 Read the first three red landings after the stop at the first failed lane (`testing/FR-1073/S4`) and record each one's minutes to its first failure as MEASURED in `docs/agents/measurements.md`. Verify the row holds the three numbers. {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from speed-up-the-dev-loop 10.6)
- [ ] 117.3 Read two landings in a row whose only difference is a file under `docs/`. Verify: the second landing's log prints `0 of N test files selected` for the plain lanes, and every gate tier lane prints that its tagged files are recorded passing. {no-behavior: a recorded run} {tokens: 5000} {tier: standard} (from speed-up-the-dev-loop 11.1)
- [ ] 117.4 Run Axonn's `version_agent_prompts_test.exs` (1339 s, MEASURED 2026-11-08) with the per-test timings and fix the cause in the test or the platform kit it calls. Verify: the file runs in under a tenth of the time, or the cause and the decision to keep it are recorded; oracle: the same assertions still run. {tokens: 15000} {tier: standard} (from speed-up-the-dev-loop 12.2)
- [ ] 117.5 Measure an agent's `mix precommit` cost per task over one week of the loop's ledger (wall time and CPU), and cut the largest step or record why not. Verify: the before and after figures are in `docs/agents/measurements.md` as MEASURED. {no-behavior: a measurement} {tokens: 10000} {tier: standard} (from speed-up-the-dev-loop 12.3)

## 118. Moved from end-one-run-on-a-memory-overrun

- [ ] 118.1 {needs: host 178} After a converge, `systemctl show user@1000.service -p ManagedOOMMemoryPressure` prints `auto`, `oomctl` lists `lagrange-runs.slice` at 60 % and not `user@1000.service`, and the next overrun ends one unit. {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from end-one-run-on-a-memory-overrun 2.2)
- [ ] 118.2 {needs: host 178} One day after a converge and a restart of both watches, count the units that ended by `oom-kill`, split into lanes at their own `MemoryMax` and the rest, against 46 on 2026-12-30. {after: 118.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard} (from end-one-run-on-a-memory-overrun 2.3)

## 119. Moved from connect-every-console-run-to-its-source

- [ ] 119.1 {needs: host 178} On the loop host, after a loop turn, read one `gate.run`, one `agent.run` and one `land.entry` outcome in the console. Verify: the three records are named in `docs/agents/measurements.md` as MEASURED. {no-behavior: a recorded run} {tokens: 8000} {tier: standard} (from connect-every-console-run-to-its-source 3.1)

## 120. Moved from settle-the-inbox-by-class

- [ ] 120.1 {needs: host 178} On the loop host, on two days, `mix lagrange.loop decide --match '*' close --dry-run` counts under 60 open undecided rows, against about 1500 on 2026-12-29. {no-behavior: a measurement} {tokens: 3000} {tier: standard} (from settle-the-inbox-by-class 4.1)
