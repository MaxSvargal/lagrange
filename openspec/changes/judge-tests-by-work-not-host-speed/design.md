## Context

A wall time or a memory sample read on a loaded host measures the host as
much as the code. Each case below was read on `server/main` at `80f15b1a8`
(`testing/FR-1350/S1` on `lane/route-heavy-runs`). Lower bounds
(`slot_rpc_test.exs:44`, `completion_build_wait_test.exs:36`) and tests
already tagged `:benchmark` (`packages/gatehouse/test/gatehouse/source_rules_test.exs:103`, `packages/lagrange_kernel/test/lagrange/http_test.exs:108`,
`packages/lagrange_engine/test/lagrange/engine/admission_concurrency_test.exs:243`) are left as they are: a slow host
only lengthens a lower bound, and the gates do not run the `:benchmark`
tier.

## Goals / Non-Goals

**Goals:** every case of D1 decided by a reading a slow host cannot move;
the same fault each old bound caught still fails its test.

**Non-Goals:** a guard against new cases (D6); any change to what a test
claims.

## Decisions

### D1. The cases and their oracles

Oracle families: **work** (a count of calls, connections, sleeps through an
injected seam, rows or outcomes), **order** (which of two events came
first), **bracket** (a stamp checked between two readings the test takes
before and after the action), **baseline** (a cost net of the same action
measured in the same run), **ceiling** (the test's own timeout ends a hang;
no assertion on time), **benchmark** (a time a scenario states, kept in a
`:benchmark` test the gates do not run).

| # | File:line | Today | Oracle |
|---|---|---|---|
| 1 | `packages/gatehouse/lib/gatehouse/capped.ex:96` (sampler), `packages/gatehouse/lib/gatehouse/memory.ex` (`over/2`) | `registries` judged by a 200 ms sample of the node | work: post-collection heap, D2 |
| 2 | the heavy pull test, line 59, on `lane/route-heavy-runs` (not on the base yet) | `there in 3995..4000` | bracket: `4000 - (after - before)..4000`, the seconds read before `put_ticket` of the running ticket and after the pull returns |
| 3 | `packages/lagrange_host/test/slot_rpc_test.exs:60` | `rpc` under 1500 ms | baseline, D3 |
| 4 | `packages/lagrange_host/test/slot_rpc_test.exs:143` | wait ended under 15 s | ceiling: the `exited` message already proves the wait ended on the node's exit |
| 5 | `packages/gatehouse/test/gatehouse/heavy_queue_test.exs:40` to `49` | start within 30 s, nothing starts in 2 s | work and ceiling, D4 |
| 6 | `packages/gatehouse/test/gatehouse/gate_preflight_test.exs:302`, `331`, `346` | preflight red under 10 s and 2 s | work: no step but the preflight ran, the exit code, the named input and `host:port`; benchmark: the times of `testing/FR-1236/S3` and `S4` |
| 7 | `packages/gatehouse/test/gatehouse/gates_cheap_before_seat_test.exs:231` | `run.ms < 60_000` | work: `run.waits == []` and `freed == nil`, already asserted |
| 8 | `packages/gatehouse/test/gatehouse/gates_cheap_stop_test.exs:267` | stop landed within 5 s of the red | work: the step's `sleep 20` sends its exit status, which is a signal's, not 0 |
| 9 | `packages/gatehouse/test/gatehouse/mutation_test.exs:226` | `ctx.elapsed < 240_000` | work: the outcome `:timeout`, already asserted; ceiling |
| 10 | `packages/gatehouse_openspec/test/claude_plugin/background_gate_test.exs:173` | commit under 5 s with a 30 s step | order, D5 |
| 11 | `packages/lagrange_ai/test/chat_test.exs:81` | stamp 3590 to 3600 s ahead | bracket |
| 12 | `packages/lagrange_browser/test/render/resources_test.exs:318` | prefetch under 2 s | work: the `(timed out)` note and the one fetched key, with `budget_ms:` an hour so only the per-resource cut can end the call; ceiling |
| 13 | `packages/lagrange_hosting/test/lagrange/hosting/beam/launch_limit_test.exs:216`, `222` | `recheck_in(30) in 8..9`, wake within 1 s | bracket on the seconds since `at` |
| 14 | `packages/lagrange_hosting/test/lagrange/hosting/beam/placement_sweep_test.exs:274`, `280` | waits under 5 s | lower bound of 600 ms kept; the configured wait of 15 minutes is past the test timeout, so a wrong wait is a ceiling failure |
| 15 | `packages/lagrange_hosting/test/lagrange/hosting/completion_build_wait_test.exs:57` | under 10 s | ceiling: the build ceiling of 600 s is past the test timeout |
| 16 | `packages/lagrange_hosting/test/lagrange/hosting/gateway_wire_test.exs:114` | refusal under 5 s | work: the version error and exactly one hello per call (a retry adds a hello) |
| 17 | `packages/lagrange_hosting/test/lagrange/hosting/routing/caddy_reconciler_confirm_test.exs:56` | confirm under 2 s | order: a stub router answering 1 s after the call gives `{:unconfirmed, :timeout}` to `confirm(name, 200)` and `:ok` to `confirm(name, 5_000)` |
| 18 | `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs:136`, `291`, `391` | turn under 2 s and 30 s | work: a counting `:sleep:` seam records no sleep and no `{:waiting, _}` notice; `wait/5` in `packages/lagrange_loop/lib/lagrange/loop/accounts.ex:209` goes through the seam |
| 19 | `packages/lagrange_loop/test/lagrange/loop/rehearse_preflight_test.exs:57`, `73` | refusal under 1 s | work: `requests == []`; benchmark: the one second of `coding-loop/FR-474` |
| 20 | `packages/lagrange_loop/test/lagrange/loop/orchestrator_handoff_test.exs:158` | stamp under 60 s old | bracket |
| 21 | `packages/lagrange_loop/test/lagrange/loop/ask_row_test.exs:66` | within 1 s of `inserted_at` | bracket between `parked.inserted_at` and a reading before the inbox is read |
| 22 | `packages/lagrange_kernel/test/lagrange/passkeys/challenges_test.exs:58` | expiry 300 s ahead within 5 s | bracket |
| 23 | `lagrange@d7b93d43ea:packages/lagrange_payments/test/recurring_test.exs:108` | clock within 60 s of now | bracket |
| 24 | `packages/lagrange_model_access/test/lagrange/model_access/delegated_termination_test.exs:93` | terminate under 3 s | work: the wedged child is gone and the wrapper's exit status is SIGKILL's; ceiling |
| 25 | `packages/lagrange_model_access/test/lagrange/model_access/delegated_stdin_test.exs:64` | EOF seen under 1 s | work: exit 0 within the ceiling; the control test already proves the same child hangs without the fix |
| 26 | `packages/lagrange_web_kit/test/lagrange_web/plugs/health_test.exs:60` | health under 2.5 s | work: the hanging stub matches `timeout: 2_000`, so the bound passed is the configured one (`testing/FR-048/S1`); ceiling |
| 27 | `packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs:122` (`testing/FR-1310/S1`), red in the 1117e train prepush on the Mac under load, 6 of 6 green alone | two children that each hold 600 MB for 10 s from their own boot, so a slow boot of one leaves the windows apart, and repeated bytes that the memory compressor shrinks under pressure | order: each child holds random bytes and says so, then waits for its stdin to close; the gate holds its own 400 MB of random bytes and keeps both children for 10 s from the moment both have said they hold, then closes their stdin; the peak bound (a lower bound) and `wall >= 10` stay |

### D2. A peak that does not depend on host speed

`Gatehouse.Capped.run/3` with `sample: true` today sums
`Process.info(pid, :memory)` over the step's processes every 200 ms. Garbage
counts the moment it is sampled, and a run twice as slow takes twice the
samples; a step that ends before 200 ms reports 0. The new peak is the
largest heap one process of the step held right after a garbage
collection. One `Gatehouse.Capped.Heaps` process holds the node's
`:erlang.system_monitor/2` with `{:large_heap, words}` at a floor of 4 MB;
it routes each report by the reporting process's group leader to the step
that owns that leader (each sampled step already has a forwarder leader of
its own) and keeps the largest per step. A collection runs when a heap
fills, which follows the step's allocations, not the clock, so two runs of
one step on one tree report one figure. Under 4 MB the peak reads 4 MB.

When `:erlang.system_monitor/0` names another process, `Heaps` does not
take it: the step falls back to the sampler and its summary row says
`sampled`. The bound (`over/2`) and `--write` are unchanged; the rows of
`ops/baselines/memory.tsv` are re-recorded once under the new measure
(task 1.3).

Rejected: a forced collection before each sample (costs every step a
collection of every process each 200 ms); rerunning a failing step alone
(`gates/FR-024`, approved in `fix-seven-loop-and-lane-gaps-found-on-1116`:
doubles the cost of a real growth and still reads a timed sample);
reporting peaks without failing, leaving `verification/FR-904` as the only
memory failure (weakens a check); per-process GC tracing (a message per
minor collection, and a traced process cannot be traced by a test).

### D3. `rpc` net of a same-run baseline

`deployment/FR-086/S3` says `rpc` answers "in well under the slot's 2 s
peer wait". The test runs the same `rpc` three times against the running
slot node: with the slot environment minus `RELEASE_VM_ARGS` and
`ERL_FLAGS` (clean), with the slot environment, and clean again. It asserts
that the slot run took less than the slower clean run plus 1000 ms, half
the peer wait. The defect it guards (the client taking the node flags)
adds the 2000 ms timer, which a loaded host does not shorten.

### D4. The queue start, by ticket state

`assert_started/2` keeps its message but its window becomes the module's
test timeout. `refute_started()` after S starts becomes a read of R's
ticket: `queued`, with `after` naming P. The admitter passes over the
queue in order, so once S has started it has already passed R over; a
zero-wait `refute_received` then catches an R that started anyway. Task
2.2 first reproduces the red with an `elixir` wrapper that waits 35 s
before it runs, to confirm the window is the cause.

### D5. The background commit, by order

The stub step waits on a `STUB_HOLD` file instead of `STUB_SLEEP 30`. The
test commits, asserts the commit exists and no verdict for it is recorded,
then writes the file and awaits the `ok` verdict under the test ceiling. A
commit that waited for the gate never returns before the file is written,
so the test hangs to its ceiling and fails.

### D6. Enforcement

The tests of D1 carry the rule for their cases; `mix gatehouse.flake PATH
--repeat 20 --load 3` is the landing measure. The guard for new cases is
the `timing_budget` row of `prevent-flaky-tests-at-the-platform` task 6.2.
This change adds an `## Handoff` note to its own tasks naming the shapes
the row should also match: a `System.monotonic_time` difference and a
`DateTime.diff/2` against `DateTime.utc_now/0` held against a constant.

### D7. The measurements page

`docs/agents/measurements.md` says each line is "the newest record behind
each rule in the other pages", with older records in
`docs/measurements/2026.md` under the same headings. Its sections from line
75 on are change evidence that back no rule in another page; they move
whole to the year file. Each rule heading above keeps one line with its
pointer, the shape commit `ed97dc4b8` left at 2676 bytes. The row is not
raised (`bring-the-agent-docs-under-their-ceilings` D2: a raise hides the
debt).

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Gatehouse.Capped` forwarder leader per sampled step | Reused as the routing key of D2. |
| `Gatehouse.Memory.over/2`, `record/2`, `rewrite/3` | Reused unchanged. |
| `:erlang.system_monitor/2` `large_heap` | Adopted for D2. |
| `Lagrange.Loop.Accounts` `:sleep` and `:clock` options | Reused as the count seam of D1 row 18. |
| `mix gatehouse.flake --repeat --load` | Reused as the landing measure. |
| `:benchmark` tier (`packages/lagrange_test_kit/lib/lagrange_test_kit/tiers.exs`, `ops/tiers.exs`) | Reused for D1 rows 6 and 19. |
| `testing/FR-1294` (steady-three) wait-on-state pattern | Reused for D4. |
| `gates/FR-024` confirming rerun | Not adopted, D2. |

## Risks / Trade-offs

- [A step's live data grows between two runs because a cache was cold]
  -> the figure follows the data held, which is the thing the bound is
  for; `registries` is measured cold and warm in task 1.3.
- [A process dies before its report is routed] -> its report is dropped;
  the peak can only read low, never high, so no false red.
- [The 4 MB floor hides small steps] -> their rows read 4 MB; the bound is
  double plus 100 MB, so no step near the floor can fail.
- [The rpc baseline still varies under load] -> the margin is 1000 ms
  against a 2000 ms timer, and the slower of two clean runs is the base.
