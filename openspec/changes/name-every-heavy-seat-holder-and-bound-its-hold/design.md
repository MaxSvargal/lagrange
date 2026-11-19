## Context

A heavy seat is a loopback port the kernel frees when its holder dies
(`testing/FR-935`). Each seat has a JSON record beside it
(`Gatehouse.HeavyRun.Records`, `~/.local/state/gatehouse/heavy-PORT`, and
`/tmp` for host seats). Two doors take a seat:

- `Gatehouse.HeavyRun.hold/3` is a whole run in the caller's own BEAM: `mix
  gatehouse.run prepush`, `mix test.lanes`, Molecule. It waits on the port
  and prints the holder once (`testing/FR-935/S2`).
- `Gatehouse.HeavyRun.admit/1` is the queue's non-waiting take for a ticket
  (`Gatehouse.HeavyRun.Queue.admit_local/3`). It answers `:busy` when no seat
  is free.

Only the second door is visible in `mix gatehouse.heavy status`, and only
the queue's runs have a hang check (`Gatehouse.HeavyRun.Queue.Watch`,
`testing/FR-1356`).

## Measurements

- MEASURED 2026-11-20 on dev1, read only (records in
  `admit-a-starved-heavy-run-within-a-bound`, design.md, and
  `docs/agents/measurements.md`):
  - Queue entry `3ed9` waited over 129 min with `waiting: load 24 over
    ceiling 24`, while the load was 12 to 15.
  - Seat 47047 and host seat 47000 were held by pid 598780, a RESHER staging
    prepush, for 6 h 15 min with 5 min 48 s of CPU, 1.5% of one core on
    average.
  - Its record: `{"label":"mix prepush","pid":"598780","dir":"/home/dev1/loops/resher.loop/staging","since":"2026-11-19T12:54:22Z"}`.
- MEASURED 2026-11-17 on the developer Mac (`route-heavy-runs-to-the-seat-that-finishes-first`):
  a green `mix prepush` took 786 s and 777 s. The dev1 prepush durations of
  a week are not yet read. Task 1.1 reads them for D3's default.

## Decisions

### D1. `:busy` writes the holder into `waiting`

`HeavyRun.admit/1` answers `{:busy, port}` with the first busy seat in place
of `:busy`. If the account's seats were all held, that is the account's
first seat; otherwise it is the host seat. `admit_local/3` reads that port's
record and marks `waiting` as `seat P held by LABEL, pid N, ACCOUNT REPO,
for M min`. A record that cannot be read gives `seat P held, no record`.
The load text of `testing/FR-1348` is written only on the load branch, as
now, so the text always names the current cause.

Enforcement: `test/gatehouse/heavy_seat_holder_test.exs`
(`testing/FR-1414/S1`, `S2`). A fake holder takes the seat through `hold/3`
in a separate OS process.

### D2. Status reads the seats, not the tickets

`Records.held/0` lists every seat of `HeavyRun.seats/0` and
`Records.host_seats/0` whose port does not bind, with its record or nil.
`status/0` prints them under `holders:`. A seat whose record token matches
a running ticket keeps the ticket's line. Any other seat gets a line of its
own: `seat P  LABEL  pid N  ACCOUNT REPO  M min`. Probing a port takes it
for a moment, so `held/0` probes with the same `seize/1` that admission
uses, and releases at once.

Enforcement: `testing/FR-1415/S1`, `S2` in `heavy_seat_holder_test.exs`.

### D3. The holder bounds itself

`hold/3` starts a linked watchdog process once it holds the seat:

- the wall time is `heavy_run: [hold_max_minutes:]` of the run's root, 120
  when unset, and 0 or nil turns it off;
- the idle rule is a `Queue.Watch` over the BEAM's own OS pid with the
  root's `hang_minutes` (`testing/FR-1356`). Output counts when the run
  writes to its group leader.

At either bound, the watchdog does five things:

1. It writes the line `heavy run LABEL ended: held N min, over the bound of
   B` (or `printed nothing and used no CPU for N min`).
2. It appends `heavy_end` with `end: wall_time` or `end: hung` to the root's
   event file.
3. It stops the run's OS children as `testing/FR-1354` does: TERM, then KILL
   after the grace.
4. It closes the seat.
5. It halts the VM with 124.

The bound sits in the holder because a waiter in another account or BEAM
cannot tell a slow run from a wedged one, and `keep-the-gate-seat-honest`
rules out ending a holder from outside.

Rejected:

- A waiter ending a holder past the bound. Its pid may be reused, and it
  crosses accounts on host seats (Open Question 3).
- A `RuntimeMaxSec` unit property. Not every caller runs in a unit; a lane's
  own `mix prepush` on the Mac does not.

Enforcement: `test/gatehouse/heavy_hold_bound_test.exs` (`testing/FR-1416/S1`
to `S3`). A fake held run blocks on a read, a minute is scaled down through
the setting, and the test checks that its child process is gone.

### D4. The record names account and repo

`Records.write/2` adds `account` (`USER`, else `whoami`) and `repo` (`git
rev-parse --show-toplevel` of the working directory, else the directory).
Readers treat both as optional, since a record of an older holder lacks
them. The waiter line of `testing/FR-935/S2` appends them.

Enforcement: `testing/FR-1417/S1` in `heavy_seat_holder_test.exs`.

## Thresholds

- `hold_max_minutes`: 120 until task 1.1. The rule: the longest green
  `prepush` on dev1 in the last 7 days times 2, rounded up to 30 minutes,
  and at least 60.
- `hang_minutes`: the existing 30 of `testing/FR-1356`, read from the same
  key.

## Reuse Record

- `Gatehouse.HeavyRun.Queue.Watch` for the idle rule, over a new root pid.
- The stop of `testing/FR-1354` (`Queue.Runner`'s TERM-then-KILL of a tree)
  for the holder's children.
- `Records.read/1`, `Records.path/1`, `HeavyRun.seats/0`, and `seize/1` for
  probing.
- `heavy_end` events of `testing/FR-1356`.
- Searched and not reused: `LagrangeHost` lane-gate `reclaim` (shell, lane
  seats only), `Gatehouse.GateSlot` holders (light slots).

## Risks

- A prepush that legitimately runs past the bound is ended. The default is
  over 9 times the measured green run, and task 1.1 sets it from dev1's own
  runs.
- A wedged BEAM can stall the watchdog too. The process stays a holder, and
  status now shows it with its run time, so a person can see it and end it.
