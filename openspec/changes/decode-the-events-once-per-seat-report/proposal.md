## Why

Every heavy-run routing decision and every loop gate's route reads a seat
report (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:974`,
`packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:39`). The report
asks for a duration for each kind the seat knows
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:357-360`). For a kind
with fewer than three green rows in the seat history, `duration/3` falls
back to the events store (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:267-277`),
and each fallback calls `Gatehouse.Events.read/2`
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:311-312`). That reads
and decodes the whole events file before it filters by kind
(`packages/gatehouse/lib/gatehouse/events.ex:88-98`). So one report decodes
the same file once per sparse kind.

On dev1 the file is 62 MB and 135,578 rows, one decode takes about 14.5 s
at the host's load, and the seat history has 7 sparse kinds. The queue
re-decides every 30 s while a run waits (`@route_ms`,
`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:40`), and its route
lines come about 44 s apart, so each decision spends about 14 s. The
figures are in design.md, Evidence.

## What Changes

- **`testing/FR-1509`: a seat report reads the events store at most once.**
  `Seat.report/2` and `Seat.duration/3` take the passed `gate_run` and `ok`
  `gate_step` seconds from one read of the events store per report, made
  only when some kind needs the fallback, and grouped by gate and by step.
  The durations, their `source` and `samples` stay as
  `testing/FR-1346` says.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| What a seat reports and where its durations come from | `testing/FR-1346` |
| How a route picks a seat | `testing/FR-1347` |
| Durations read at the seat's current load | `testing/FR-1500` (approved, `draft/gaps-1123`) |

## Non-Goals

- A cache of decoded events across reports, or an index file. One read per
  report removes the repeat; the file's own growth is a separate concern.
- Changing which samples a duration uses.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: FR-1509 is added.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` (the fallback reads
  one prepared map instead of the store).
- `packages/gatehouse/test/gatehouse/heavy_seat_test.exs`.
- No resource or migration changes.

## Metric

- Wall time of one `Seat.report/2` on dev1: baseline up to 7 decodes
  (about 100 s at load 45), target one decode (about 15 s) or none when
  every kind has three green rows.
- Route line spacing in a waiting ticket's queue log: baseline about 44 s
  against the 30 s cache, target about 30 s plus one decode.
