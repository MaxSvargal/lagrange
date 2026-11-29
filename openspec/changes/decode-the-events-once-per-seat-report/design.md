## Context

`Gatehouse.HeavyRun.Seat.report/2` builds `durations` with one
`duration/3` call per kind
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:357-360`). A kind with
fewer than three green rows in the seat history falls back to
`events(kind, root)`
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:293-309`), and each
call reads the store through `Gatehouse.Events.read/2`, which decodes every
row of the file and filters by kind afterwards
(`packages/gatehouse/lib/gatehouse/events.ex:88-98`). Nothing keeps the
decoded rows between the calls. The report is built by the heavy queue for
each routing decision of a waiting ticket, cached for 30 s
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:960-975`), by each
loop gate's route (`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:39`),
by the pull of a remote report
(`packages/gatehouse/lib/gatehouse/heavy_run/pull.ex:30`) and by
`mix gatehouse.heavy seat`.

## Decisions

### D1. The report prepares the fallback samples once

`report/2` computes the kinds first. When any kind has fewer than
`@least` green rows, it calls the reader once with no `kind:` filter
narrower than the two kinds it needs, and builds two maps: passed
`gate_run` seconds by `gate`, and `ok` `gate_step` seconds by `step`, each
in file order. `duration/4` takes that prepared map; `duration/3` without
it keeps today's per-kind read, so its other callers do not change.

The reader is `Gatehouse.Events.read/2` unless `opts[:read_events]` names
another function, which is how the test counts calls.

Alternative rejected: a cache keyed by the file's size and mtime across
reports. It would save more on a busy queue, but it adds state to a
function that is read without the queue lock, and one read per report
already removes the factor of up to 7.

Alternative rejected: decoding only lines that contain `"gate_run"` or
`"gate_step"` by a binary match before the JSON decode. It is a further
saving inside the one read and can follow; it changes what an `exclude`
row sees and needs its own test.

### D2. What stays

The samples, their order and the median are as today, so `source`,
`samples` and `seconds` match a per-kind read (`testing/FR-1509/S1`).
`testing/FR-1500` (approved) changes which history rows count by load; it
does not touch the fallback read, and both can land in either order.

## Evidence

MEASURED 2026-11-23 on 130.17.17.61 (16 cores, load average 45 to 50), read
only:

| What | Figure | How |
|---|---|---|
| dev1's events store | 62,166,932 bytes, 135,578 rows, 3,344 `gate_run` rows | `ls -la`, `wc -l`, `grep -c` on `/home/dev1/loops/lagrange/.git/gatehouse/events.jsonl` |
| One full decode as `Events.decode/1` does it | 15.83 s wall (7.55 s user, 4.62 s sys), of which about 1.3 s is VM start | `elixir -e` with `String.split` and `JSON.decode` on a copy, `nice -n 19` |
| Kinds in dev1's seat history with fewer than 3 green rows | 7: `step:boundary.packages`, `step:tree_guards`, `step:affected`, `step:loop.rehearsal`, `env MIX_ENV=test`, `mix test`, `step:package_surface` | `awk` over `/home/dev1/.local/state/gatehouse/seat-history.tsv` |

So one report on dev1 can decode the file up to 7 times, about 100 s.

From the audit run of 2026-11-23 (read only, same host): a waiting heavy
ticket (`4b2a`, 2026-11-22) wrote 47 route lines over 2,055 s of queueing,
one every 43.7 s against the 30 s cache, so a decision took about 13.7 s;
loop gate logs with a route line numbered 211 on 2026-11-22 and 154 by
noon on 2026-11-23; queued heavy time per day from the tickets was 2.7 to
14.3 h.

ESTIMATED from those: loop gate routes spend at least 211 x 13.7 s, about
48 min a day, of gate wall time; waiting tickets spend 0.8 to 4.4 core-hours
a day deciding. Both grow with the store, which gains about 10,000 rows a
day.

## Reuse record

- `Gatehouse.Events.read/2`, unchanged.
- The fixture seat history and events of `heavy_seat_test.exs`.

## Enforcement

- `testing/FR-1509/S1` and `S2` in
  `packages/gatehouse/test/gatehouse/heavy_seat_test.exs`.

## Risks / Trade-offs

- **Memory.** One decode holds the whole store once, as each of today's
  reads already does; the prepared maps hold only seconds.
