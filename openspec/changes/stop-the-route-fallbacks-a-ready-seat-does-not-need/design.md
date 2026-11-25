## Context

A loop gate picks a seat with `Gatehouse.HeavyRun.Route.decide/4` and
sends the run with `mix gatehouse.remote`, which packs the tree and pipes
it to `ssh HOST lagrange-lane-gate REPO precommit`. Any refusal makes the
loop run the gate locally (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:176-182`).
This change removes four refusals and one false tie that come from the
client and the seat disagreeing about plumbing, not about capacity.

## Evidence

All MEASURED 2026-11-23, read only.

- Route lines, `/home/dev1/loops/_loop/gates/*.log` on 130.17.17.61
  (2,970 logs; route lines since 2026-11-21, 196 of them). On 2026-11-22,
  115 runs chose `check-178`: 72 ran there and 43 fell back. The text
  printed before "refused the run": 26 "idle cores ... below the floor",
  11 "all 8 lane-gate seats of lagrange are busy", 9 "the bundle failed
  (fatal: Refusing to create empty bundle.)", 5 `The task
  "gatehouse.remote" could not be found`, 3 "Can't continue due to errors on
  dependencies".
- `not answering` in route lines: 183 `dev1@130.17.17.61 ... Permission
  denied (publickey)`, 16 `gate@178.172.172.255 ... Permission denied
  (publickey)`, 8 `check-178 ... ** (Mix) mix gatehouse.heavy: no
  executable named seat`.
- Estimates: of 199 precommit route lines, 70 show the same seconds for
  local and `check-178`, 60 differ, and 69 have no 178 estimate. The local
  figure is the median of 5 rows of `/home/dev1/.local/state/gatehouse/seat-history.tsv`:
  the route lines show 95 s (26 lines), 3,333 s (22), 1,239 s (21),
  3,560 s (18) and 45 s (12). The 64 green `mix precommit` rows range from 17 s
  to 5,619 s.
- 178's own figure exists under another kind. Its
  `~/.local/state/gatehouse/seat-history.tsv` holds 26 `step:precommit`
  rows (4 green, 2,300 to 2,752 s). Its journal holds 67 green lane-gate
  precommit units with a median wall of 394 s and a median of 1,473 s CPU.
- Load at the time of reading: 130.17.17.61 at 61 to 70 on 16 cores
  (`vmstat 5`: 52 to 74 runnable, 6 to 10% steal); 178 at 13.2 on 32 vCPU,
  24% steal and 49% idle over 5 s of `/proc/stat`.
- Cost of one fallback, from `/home/dev1/loops/lagrange/.git/gatehouse/events.jsonl`
  (`gate_run`, loop precommit, since 2026-11-15): green median 149 s
  (n 1,094), red median 908 s (n 451). On 178, a green precommit used 3.5
  cores over its wall. ESTIMATED: the 17 to 25 avoidable fallbacks a day
  cost the loop host about 4 to 15 core-hours a day.

## Goals / Non-Goals

**Goals:** a seat that can take the run receives it; a route line compares
two measured figures or says it did not.

**Non-Goals:** the proposal's list. No floor, ceiling or seat count moves.

## Decisions

### D1. An empty bundle means "send the commit name" (`coding-loop/FR-770`)

`Offload.bundle/2` first asks `git merge-base --is-ancestor COMMIT BASE`.
When it is, the client sends a zero-length bundle with the header line
`commit SHA`, and the lane gate checks that commit out of its mirror after
the fetch it already does. Rejected: always committing a throwaway child
(a new tree sha each time, so the step cache keys miss).

### D2. The seat report reads the remote's main (`coding-loop/FR-771`)

Before it answers `heavy`, the lane gate fast-forwards the first clone to
`origin/main` when it is idle (no seat holds it), at most once per five
minutes, and runs `mix deps.get` only when `mix.lock` moved. A clone that
cannot move answers with the plain `heavy status` fields that every
version has. Rejected: a report from the installed shell script alone (it
would duplicate `Gatehouse.HeavyRun.Seat.report/1`).

### D3. One kind name for one gate (`coding-loop/FR-772`)

`Seat.kind/1` maps `["mix", "gatehouse.step", "precommit" | _]` and
`["mix", "precommit" | _]` to the same kind `precommit`. `Route.estimated/3`
marks a borrowed figure, the route line prints `(borrowed)`, and a tie
against a borrowed figure goes to the seat with the lower load per core,
not to local. Rejected: copying 178's rows into the loop host's history
(two writers, one file).

### D4. The loop host is never its own remote (`coding-loop/FR-773`)

`Remote.seats/2` drops a seat whose host resolves to an address of this
machine and whose user is the current user. The hand-back row stays for
the Mac, where it names a different host.

## Risks / Trade-offs

- [The seat's mirror lacks the commit it is told to check out] → the lane
  gate fetches the base first, as today; a missing commit is a refusal that
  names the sha, and the client sends a full bundle once.
- [Fast-forwarding the first clone races a run] → only an idle clone moves,
  under the seat lock the run already takes.

## Forward review

### Related changes

`route-each-loop-gate-to-the-seat-that-finishes-first` (the route this
corrects); `automate-the-orchestrators-routine-found-on-1123` (FR-764,
the compile before the route); `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
(draft, what happens after a capacity refusal); `schedule-gate-work-by-measured-cost`.

### Options

Two-way door: each decision is a client or script change with no stored
data; reverting it restores today's fallbacks.

### Load and time budget

One `git merge-base` (under 50 ms) per routed run; one fast-forward of an
idle clone per five minutes on the check host. MEASURED baseline: a
fallback costs a loop-host precommit, median 149 s green and 908 s red.

### Complexity

O(1) per routed run.

### Resource bounds

No new process. The fast-forward runs inside the existing `heavy` answer
under its 20 s report deadline (`GATEHOUSE_SEAT_REPORT_MS`).

### Recursion and re-entry

None: the report and the run already take the seat lock.

### Failure and degraded mode

Any new path that fails falls back to today's behaviour: a full bundle, the
old report, the borrowed figure (now named).

### Security and tenancy

n/a: no new credential or host; fewer SSH attempts.

### Public interface

The route line prints `(borrowed)`; the bundle header may carry `commit SHA`.

### Observability

The counts in the proposal's Metric come from the route lines in
`/home/dev1/loops/_loop/gates/`; `mix gatehouse.heavy status` names the
seat's kind rows.

### Second and third step

With true estimates both ways, `schedule-gate-work-by-measured-cost` can
weigh the seats by measured work.
