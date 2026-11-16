## Context

See proposal.md, Why. `Gatehouse.HeavyRun` holds a seat by binding a
loopback port (47047 and up, `testing/FR-935`); the kernel frees the port
when the holder dies, which is why seats never leak. `hold/3` retries every
second until `GATEHOUSE_HEAVY_WAIT_MS` and records a `wait` event.
`lagrange-prepush` starts `systemd-run --user --unit=lagrange-prepush-SHORT
--slice=prepush.slice`, writes an exit file, and refuses when all its seats
are busy. `take-heavy-run-turns-across-a-hosts-products` adds a host seat
(`GATEHOUSE_HOST_HEAVY_RUNS`, `testing/FR-1231`).

## Goals / Non-Goals

**Goals:** one verb to queue, one to wait, one to look; order by arrival;
nothing a caller has to poll.

**Non-Goals:** priority classes; cross-host queues.

## Decisions

- **D1. Tickets in a directory, admission under `flock`.** Each run is a
  ticket file `QUEUE/ID.json` (id, command, cwd, env names, `after`,
  timeout, enqueue time, state), written by rename so a reader never sees
  half a file. The admitter takes `flock QUEUE/.lock`, picks the oldest
  admissible ticket and starts it. Buildkite concurrency groups admit FIFO
  the same way, and start the job's timeout at admission. *Alternative:* a
  database table. Rejected: the queue must work on a developer machine and
  before any database is up.
- **D2. The seat stays the port.** An admitted run binds the seat port as
  today, so seat freedom on holder death is still the kernel's. The queue
  only decides who binds next.
- **D3. Runs start as units where there is systemd.** On a Linux host the
  admitter runs the command with `systemd-run --user --slice=heavy.slice
  --unit=gatehouse-heavy-ID --property=RuntimeMaxSec=TIMEOUT`; the
  timeout clock starts at admission. On macOS the run is a detached child
  with a pid file. In both the exit code is written into the ticket.
- **D4. The caller does not poll.** `wait` is one blocking call. Inside, it
  reads the ticket once a second (the same cadence `hold/3` uses) and
  returns on its final state; a deadline returns 124. *Alternative:* a file
  watcher. Rejected for now: no watcher library is in `mix.lock`, and a
  one-second read of one small file costs nothing; the point is that no
  caller writes its own until-loop.
- **D5. Reboot.** A `gatehouse-heavy-boot.service` marks `running` tickets
  `lost` and starts the admitter. `queued` tickets keep their order by
  enqueue time.
- **D6. The old entry stays.** `mix gatehouse.heavy -- CMD` is `enqueue`
  then `wait`, so existing callers keep working and gain order.

## Edge cases

- **Concurrent enqueue:** an id is the enqueue time in microseconds and
  four random hex digits, written under the queue lock, so two enqueues
  never share an id and admission order is stable.
- **Host reboot mid-run:** D5.
- **A waiter that dies:** the run continues; another `wait ID` attaches.
- **An `--after` run that is `lost`:** its dependants are admitted; `lost`
  is ended.
- **Stale mirror, partial batch, wrong classification:** not in this path.
- **Notifications lost:** the ticket file is the record; the verdict stream
  (draft `act-on-every-red-verdict-at-once`) reads it.

## Reuse record

- `Gatehouse.HeavyRun` seats and `wait` events (`testing/FR-935`).
- The host seat of `testing/FR-1231`.
- `lagrange-prepush` units and `prepush.slice`; the queue replaces its
  refusal and its `--wait` loop over the exit file.
- `hold/3`'s one-second retry cadence for D4; a file watcher dependency was
  considered and not adopted (none is in `mix.lock`).
- Buildkite concurrency groups, `flock(1)` and systemd slices, from the
  practices note of 2026-11-13.

## Risks / Trade-offs

- [A long queue hides a stuck holder] -> `status` shows run time, and the
  timeout from admission ends it.
- [The admitter dies] -> every `enqueue` and every run's exit also runs the
  admitter, so there is no single daemon to lose.

## Amendment 2026-11-14

### D7. The prepush script enqueues

`lagrange-prepush` keeps the lock and the count of `deployment/FR-317`.
When the count is `PREPUSH_SEATS` or more it no longer exits: it runs `mix
gatehouse.heavy enqueue --branch B --sha S -- <the prepush command>`,
prints `queued ID` and exits 0. The ticket gains `branch` and `sha`. At
enqueue of a branch other than `main`, under the queue lock already taken
for the id, each `queued` ticket of the same branch whose sha is an
ancestor of `S` (`git merge-base --is-ancestor`) becomes `superseded`, with
`superseded by <short>` appended to its log; `wait` returns 130 for it. A
running run is superseded by `deployment/FR-318` as before. `--wait ID` is
`mix gatehouse.heavy wait ID`, so it needs no unit and works on a queued id.
*Alternative:* the caller's retry (`lagrange-green`) as the queue, which
`bind-prepush-seats-and-supersede-older-proofs` chose. Rejected: the retry
has no order and no id, and it woke the orchestrator on 2026-11-14.

## Note 2026-11-15: edit-safety against the ad hoc list-file queue

MEASURED 2026-11-15: the gate host's operators chain prepushes with a serial script over a list file that exits at the end of the file; an appended line after the last read is lost until a new unit starts it, and reordering rewrites the file in place. D1's ticket directory removes both causes for enqueue: a ticket is written by rename, the admitter takes `flock` and runs at each enqueue and each run's exit, so an enqueue after the last admission starts one. Two things the design does not decide yet, for an amendment:

- *A sha with a verdict.* Because the ticket records the sha (D7) and the final state, the start could look up the newest ticket of the same repository, branch and sha and return its verdict unless `--again` is given. Supersession (D7) only touches queued runs of an ancestor, so it does not cover a sha that has already ended.
- *Reorder.* Ids sort by enqueue time (Edge cases, concurrent enqueue), so admission is the sort of the ids. A `move` needs a separate order key in the ticket, `order`, defaulting to the id, so a move rewrites one ticket under the lock and never renames ids that callers hold.
