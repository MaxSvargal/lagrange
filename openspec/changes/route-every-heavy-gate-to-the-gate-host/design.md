## Context

The loop host 130.17.17.61 (16 cores) runs the loops of Lagrange and RESHER,
their host prepush units and their coding sessions. The check host
178.172.172.255 runs `lagrange-lane-gate` seats for both products. Routing to
178 exists for the loop's precommit (`coding-loop/FR-723`), for the loop's
staging and landing prepush (`coding-loop/FR-729`) and for a ticket of the
heavy queue (`testing/FR-1347`). It does not exist for the host prepush helper,
and a consumer's loop gets none of it until its pin moves.

## Evidence

MEASURED 2026-11-24 by dev2 on 130.17.17.61, read-only. Sources: the
`gate_run` events of the last 24 h in the loop database (read in a
`BEGIN READ ONLY` transaction as dev1), each event's log under
`/home/dev1/loops/_loop/gates`, `/home/dev1/loops/logs/prepush-91b86aa6.*`,
`ps`, and `/proc/loadavg` of both hosts. Window: 2026-11-23 05:42 to
2026-11-24 05:42 UTC. A run is "remote" when its log holds the seat line
`lane-gate: seat N of REPO runs tree`, "fallback" when it holds
`; running here`, "kept local" when its route line ends `-> local`, and "no
route" when its log has no route line. Seconds are the event's
`duration_ms`, which include waits.

| Repo, gate | Remote | Fallback | Kept local | No route |
|---|---|---|---|---|
| lagrange precommit | 57, 22,715 s | 8, 9,722 s | 23, 25,044 s | 0 |
| lagrange prepush | 10, 11,202 s | 0 | 6, 22,068 s | 0 |
| resher precommit | 51, 96,656 s | 45, 200,152 s | 10, 22,255 s | 3, 30,705 s |
| resher prepush | 0 | 0 | 0 | 4, 17,443 s |
| Total | 118, 130,573 s | 53, 209,874 s | 39, 69,367 s | 7, 48,148 s |

So 99 of 217 runs (46%) and 327,389 of 457,962 s (71%) ran on 130.

Fallback causes, read from the lines before `running here`:

| Cause | Where it arose | Runs | Seconds on 130 |
|---|---|---|---|
| `The task "gatehouse.remote" could not be found` | the RESHER worktree on 130 | 24 | 62,234 |
| `N idle cores of 32, below the floor` | 178's lane gate | 25 (17 resher, 8 lagrange) | 41,938 |
| `lock mismatch: the dependency is out of date` (dep `lagrange`) | the RESHER worktree on 130 | 2 | 44 |
| `its mirror holds no commit of this branch's history` | the client on 130 | 1 | 22,823 |
| ssh lost after the run started | the connection | 1 | 82,834 |

A third `lock mismatch` log (`0db9e9ea-precommit-677fc61.log`) is counted
under "could not be found". None of the 26 local causes reached 178; each
log has the route line `-> check-178` and then the error, with no seat line.
Kept-local lines: 16 "check-178 not answering (does not answer within 20 s)",
23 a tie or a loss with 1 to 3 runs held on 178.

The RESHER loop's landing prepush `c0f6a885-prepush-c8134a4.log`
(2026-11-24 05:23 UTC, 3,929 s, exit 75) opens with the cheap stage and then
repeats `heavy run: mix prepush is waiting for mix prepush (pid 2413257 ...
/home/dev1/prepush/lagrange)` until `waited 60 min`. It has no route line. The
RESHER loop units run `lagrange.loop run` from RESHER's dependencies, pinned
at `6c7f0bad` (`resher@e9ea2753ae24:mix.exs:149`). At `6c7f0bad`,
`route?/2` routes `precommit` only, `Runner` passes no `route: true` to the
finish gate, `Staging` none to its grade, and `ready.ex` does not exist.
On Lagrange main, `e6c11c68d` (2026-11-22 13:00) added the prepush routing and
`a654218c0` (2026-11-24 02:56 +0300) the ready check; `a654218c0` holds both
and is an ancestor of main `526adf831`. All 4 RESHER prepushes of the window
had no route line (exits 124, 75, 75, 75). The Lagrange loop's prepushes,
which run main's code, routed 10 of 16 (`f321d216-prepush-981b2f6.log`:
`-> check-178`, 586 s, green).

The host prepush unit `91b86aa6` (Lagrange `main`, `green-full`) ran from
02:40:40 to 05:41:18 UTC: 10,838 s, exit 124, `heavy run: mix prepush ended:
held 180.0 min, over the bound of 180 min`. Its `affected` step failed after
9,488.8 s at load 160.65 over ceiling 24, and 9 tests "passed alone 3 times,
failed under load". On 130 `/home/dev1/.config/lagrange/prepush*.env` hold
`PREPUSH_QUEUE=''`, `PREPUSH_HOST_HEAVY_RUNS=1`; the unit had no `.queue` file,
so it never entered the heavy queue. At 05:41 UTC the next unit, RESHER main
`25ffca45`, started on 130 the same way. No full prepush of either product
ran on 178 in the window; the longest green prepush there was
`3b255990-prepush-6d487f8.log`, 1,402 s, and the longest red
`642dd30a-prepush-4567ad7.log`, 3,286 s.

Load at 05:45 UTC: 130 at 58.68 / 52.89 / 43.76 on 16 cores; 178 at
60.30 / 47.97 / 34.23 (`ssh gate@178.172.172.255 cat /proc/loadavg`). 178
had no room at that minute; at 01:56 UTC it reported load 3.78 while 130 was
at 74.93.

## Decisions

### D1. The helper enqueues a `prepush` ticket by commit (FR-580, FR-1524)

The helper always enqueues through `mix gatehouse.heavy enqueue --kind
prepush --branch B --sha S --repo MIRROR`, whether or not `PREPUSH_QUEUE` is
set; an empty `PREPUSH_QUEUE` means "the queue of the installed gatehouse".
`--kind` sets the ticket's `kind`, which `Seat.ticket_kind/1` already reads
first. The router then routes it like any prepush ticket.

A routed ticket that names `sha` and `repo` is packed from `repo` at `sha`
over the newest base the seat holds, and sent by name when the seat's mirror
already holds it. Only `main`, or a branch whose commit already contains the
head of `main`, is routable: the helper merges `main` into a branch on its
own clone, which a remote seat does not do. Any other branch stays here with
the reason `the branch is behind main; the merge runs here`.

Rejected: pointing the ticket's root at the seat clone. The clone is
prepared only after admission and is shared by the helper's seats, so its
tree at enqueue time is not the run's.

### D2. A routed run writes the helper's files (FR-580)

The ticket carries an end hook, the helper's `--routed SHORTSHA`. When a
routed run ends, the queue runs it with the seat's name, the exit and the
log path. It writes `prepush-SHORTSHA.log` (the route line, then the seat's
output), `.exit`, and the verdict row `green-full` or red with `seat:` set,
exactly as the unit writes them. `lagrange-green` and `--wait` need no
change.

### D3. A local refusal is named and retried once (FR-824)

`on_seat/5` already finds the seat's line. A non-zero exit without it is a
local refusal when the output holds no `lane-gate:` or `gatehouse.remote:`
line. The gate then runs `Lagrange.Loop.Ready.check/2` and `mix
deps.compile` in the worktree once, and calls the seat once more. A second
local refusal runs the gate here with the reason `not ready here: LINE`, where
LINE is the last line of the output. A seat's refusal keeps today's path.

### D4. The `gate_run` event carries the route (FR-824)

`check/4` returns `route: %{"place" => "remote" | "local", "seat" => NAME |
nil, "reason" => TEXT | nil}`, and `Runner` copies it into the event's data.
`reason` is nil for a remote run and for a local run with no seats; it is the
route line's tail for a kept-local run, and the refusal for a fallback.

## Reuse record

- `Gatehouse.HeavyRun.Route.decide/4`, `Remote.report/1`, `Remote.run/2`, the
  queue's `route/2` and `run_admitted/2` for refused runs, unchanged.
- `Lagrange.Loop.Ready.check/2` of `coding-loop/FR-691`.
- The fake queue and fake `mix` of `loop_host_prepush_queue_test.exs`.

## Enforcement

- `deployment/FR-580/S1` to `S3` in `packages/lagrange_host/test/loop_host_prepush_route_test.exs`.
- `testing/FR-1524/S1`, `S2` in `packages/gatehouse/test/gatehouse/heavy_queue_test.exs`.
- `coding-loop/FR-824/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs`.

## Risks / Trade-offs

- **178 is busy too.** At 05:45 UTC both hosts were near load 60. The
  router keeps a run here when 178 would not finish first, and the reason is
  recorded, so the share is measurable instead of guessed.
- **A remote main prepush records no pass on 130.** `Remote.run/2` records a
  green `prepush` for the commit (`testing/FR-1446`); the verdict row of D2 is
  the one `lagrange-green` reads.
- **One retry adds a compile.** It runs only after a local refusal, which today
  costs a full local gate.
