## Why

MEASURED 2026-11-20 on the loop host dev1 (`dev1@130.17.17.61`, 16 cores,
read only, 19:00 to 21:20 MSK; records in
`admit-a-starved-heavy-run-within-a-bound`, design.md, Measurements):

- Queue entry `1795104445346483-3ed9`, `mix gatehouse.step package_surface
  --all` of the Lagrange lane gate, waited 129 minutes and more. Entries 2
  and 3 waited 121 and 62 minutes behind it. This held the `green` ref, so
  the loops got no new code.
- `mix gatehouse.heavy status` said `holders: none` and
  `waiting: load 24 over ceiling 24` the whole time. The load was 12 to 15,
  and its five-minute figure never reached 24 in a 57-minute trace.
- The real wait was a busy seat. `~/.local/state/gatehouse/heavy-47047` named
  pid 598780, `mix prepush`, directory
  `/home/dev1/loops/resher.loop/staging`, since 15:54 MSK. That is a RESHER
  staging `mix gatehouse.run prepush --base main --json`, started by
  `Lagrange.Loop.Staging` in the scope unit
  `lagrange-gate-baf578f040ae-1795089938`
  (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:340`). It was alive
  6 h 15 min with 5 min 48 s of CPU, reparented to `systemd --user`. A green
  prepush takes about 13 minutes.

Four gaps let one hung holder stop the account's heavy work for hours
without a word:

1. On `:busy` the queue keeps the ticket's last `waiting` text
   (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:585`, `admit_local/3`).
   The text named a load from an earlier pass, so the reader chased the load.
2. `status/0` (`queue.ex:457`) lists only tickets as holders. A seat taken by
   `Gatehouse.HeavyRun.hold/3` (`packages/gatehouse/lib/gatehouse/heavy_run.ex:41`),
   the door of `mix gatehouse.run prepush`, `mix test.lanes` and Molecule
   (`testing/FR-935/S6`), is invisible there.
3. Nothing bounds a `hold/3` holder. `testing/FR-1356` ends a hung queue run,
   but only for tickets. `deployment/FR-448` (`lane/lane-gate-hangup`) bounds a
   lane-gate run, but not a staging prepush, and `Lagrange.Loop.Gate.check/4`
   runs its command with no time limit.
4. The seat record (`Gatehouse.HeavyRun.Records.write/2`) holds a label, pid,
   directory and start time. It does not say which account or product holds
   the seat. RESHER's loop runs as `dev1`, so its staging prepush took the
   first seat of Lagrange's account, port 47047.

MEASURED 2026-11-22 18:56 to 19:05 MSK on the check host 178
(`gate@178.172.172.255`, 32 vCPU, load 4 to 5), read only, after its lane-gate
floor went to 10 (check-host-178 `346c278`):

- The route reported `1 held, 7 queued, 2 heavy seats`. "2 heavy seats" is the
  count (`GATEHOUSE_HEAVY_RUNS=2` in `lane-gate-*.env`), not two holders.
  Seats are ports 47047 and 47045 (`packages/gatehouse/lib/gatehouse/heavy_run.ex:423`).
  Only 47047 listened, held by pid 2754488: the gate account's own staging
  `mix gatehouse.run prepush --base main --json` in scope
  `lagrange-gate-c75688f9c455-1795350235`, record `since 2026-11-22T12:38:09Z`,
  alive and working (1.7 cores in a 10 s sample). 47045 was free.
- The 7 queued tickets of `queue-47047` are `step:precommit` (resher) and
  `step:tree_guards` (lagrange) lane-gate runs, every runner alive. The head,
  `1795353696370387-8907` (resher-5, runner pid 2863864, started 16:21 MSK),
  waited `seat 47047 held by mix prepush, pid 2754488, ... for 198 min`. Its
  environment has no `GATEHOUSE_HEAVY_RUNS`: its unit was started before the
  resher row's env carried it, so for it the host has one seat. The six
  behind it carry `GATEHOUSE_HEAVY_RUNS=2`, but admission is strictly the
  oldest ticket first (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:756`,
  `next/1` at 1274), so all seven waited on one seat with the other free.
- The holder was past the bound of `testing/FR-1416` (180 min from 12:38Z,
  18:38 MSK) and still held at 19:04 MSK, although its tree `c75688f9c` carries
  `Gatehouse.HeavyRun.Bound`. Task 4.2 reads why.
- 3 tickets were `lost` and 4 `heavy-PORT` records name ports that are no seat
  (11770, 24139, 27721, 29956); none blocks anything.

## Existing coverage, checked

- `keep-the-gate-seat-honest` (draft, no task ticked) changes
  `testing/FR-935`. Its holder refreshes its record with its step and last
  output, its waiters reprint the holder every minute, and a silent holder is
  reported. It never ends a holder (Non-Goals: "Killing a silent holder").
  This change composes with it: its silence figure joins the `waiting` text
  of `testing/FR-1414` when it lands, and `testing/FR-1416` here is the bound
  it leaves out. Whichever lands later rebases.
- `end-a-lane-gate-run-when-its-client-hangs-up` (approved, on
  `lane/lane-gate-hangup`) ends a lane-gate run whose client hung up and
  gives it a wall time (`deployment/FR-446`, `FR-448`). That covers runs
  `lagrange-lane-gate` starts. A staging prepush, a lane's own `mix prepush`
  and a Molecule run take a seat without that entry.
- `testing/FR-1356` (`Gatehouse.HeavyRun.Queue.Watch`) ends a queue run that
  printed nothing and used under 1% of a core for `hang_minutes`. 598780
  averaged 1.5% of a core, so that rule alone might not have ended it even
  had it applied.
- `admit-a-starved-heavy-run-within-a-bound` (approved, implemented on
  `lane/heavy-starvation`) bounds a wait on the load. Its D1 counts no
  busy-seat wait, by design, so it does not cover this case.
- `take-heavy-run-turns-across-a-hosts-products` (`testing/FR-1231`) makes
  heavy runs of a host's products take turns on purpose. A shared seat is
  right. What is wrong is a holder nobody can see or bound.

## What Changes

- **A queued run waiting on a held seat names the holder**
  (`testing/FR-1414`). On `:busy`, the ticket's `waiting` text is replaced
  with the holder of the first busy seat, read from its record: `seat P held
  by LABEL, pid N, ACCOUNT REPO, for M min` (and for a host seat, its port).
  The load text appears only while the load keeps the run back.
- **Status lists every held seat** (`testing/FR-1415`). Under `holders:`,
  `mix gatehouse.heavy status` lists each held seat of the account and each
  held host seat, whether or not a ticket of the queue holds it, with the
  record's label, pid, account, repo and run time. A held seat with no
  readable record says `held, no record`.
- **A `hold/3` holder has a bound** (`testing/FR-1416`). A holder ends its
  own run when either of these is true:
  - it has held its seat for `heavy_run: [hold_max_minutes:]` (default 180, MEASURED 2026-11-20 by task 1.1);
  - it and every process it started printed nothing and used under 1% of
    one core for `hang_minutes`. This is the `testing/FR-1356` rule and
    setting.
  To end, it stops its processes as a cancel does (`testing/FR-1354`),
  frees its seat and exits 124. Its last line names the bound, and it
  appends a `heavy_end` event with `end: hung` or `end: wall_time`. A waiter
  never ends another process's holder.
- **The seat record names its account and repo** (`testing/FR-1417`). The
  record adds `account` (the user name) and `repo` (the top-level directory
  of the holder's git work tree, else its directory). The waiting text, status
  and the waiter line of `testing/FR-935/S2` show both.

- **The queue's seats are one figure for every ticket** (`testing/FR-1490`).
  A runner takes the seat count and first port the queue recorded, not its
  own environment's, so a ticket started under another `GATEHOUSE_HEAVY_RUNS`
  neither blocks a free seat at the head nor overfills the host. The count
  is written beside the queue (`seats.json`) by the runner whose environment
  names it, and a waiting text names both the held seat and the count.

## Non-Goals

- Ending pid 598780 on dev1. That is the owner's call, made outside this
  change.
- A seat port per product on one host. See Open Questions.
- A wall time for `Lagrange.Loop.Gate.check/4` itself. The holder's bound
  ends the command it runs, and the loop then sees a red or ungraded run.
- Changing `testing/FR-1356`. Queue runs keep their own check.

## Capabilities

- `testing`: `FR-1414`, `FR-1415`, `FR-1416`, `FR-1417` and `FR-1490` added.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run.ex` (`hold/3` gains the bound),
  `heavy_run/records.ex` (two fields and a reader of every held seat),
  `heavy_run/queue.ex` (`admit_local/3`, `status/0`),
  `heavy_run/queue/watch.ex` (reused for a holder's processes).
- Two new test files in `packages/gatehouse/test/gatehouse/`.
- `packages/gatehouse/CHANGELOG.md` and `usage-rules.md` for
  `hold_max_minutes`.
- dev1 picks the change up through the `green` ref like any gatehouse change.
  It needs no converge.

## Open Questions

1. **A seat per product, or one shared seat with the owner named?**
   - (a) One shared seat, as `testing/FR-1231` intends, with account and repo
     in the record (`testing/FR-1417`).
   - (b) RESHER's loop sets its own `GATEHOUSE_HEAVY_PORT`, so its runs never
     wait on Lagrange's and the reverse.
   - Recommended: (a). On a 16-core host two full runs slowed each other
     into test timeouts (MEASURED 2026-11-13, in
     `take-heavy-run-turns-across-a-hosts-products`). The harm here was the
     unbounded, invisible holder, not the sharing.
2. **The default of `hold_max_minutes`.**
   - (a) 120 until task 1.1 reads the week's `prepush` durations on dev1,
     then the longest green run times 2, rounded up to 30 minutes.
   - (b) No default, and off unless set.
   - Recommended: (a). An unset bound is how 598780 held 6 hours.
3. **Should a waiter end a holder past twice the bound, in case the holder's
   own watchdog is wedged?**
   - (a) No. The holder bounds itself, and a person ends a wedged one.
   - (b) Yes, by SIGTERM to the record's pid when its token still matches.
   - Recommended: (a), as in `keep-the-gate-seat-honest`. Revisit if task
     4.1 on dev1 sees a holder outlive its bound.
