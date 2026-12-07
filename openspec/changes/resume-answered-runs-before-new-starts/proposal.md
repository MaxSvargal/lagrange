## Why

When the person or the orchestrator answers an ask, the run is nearly done work: its branch and its task wait on that one answer. A new change started in its place begins from nothing. The operator approved on 2026-12-07: in each tick, decided deliveries take free loop slots before any new change starts.

`hand-an-answer-back-to-the-watch` (`coding-loop/FR-462`) counts a delivery against the loop limit as room allows, and `Watch.ticked/3` does start the recorded deliveries out of the free room before `decide/2` starts loops (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:254`). Two things still let starts go first:

- The `answers` share (`coding-loop/FR-733`) caps a watch's deliveries at once, 4 by default, and the room past it goes to new starts while dozens of answers stay due (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:3290`).
- Each repository's watch ticks on its own, and `in_flight/2` drops every `lagrange-answer-*` unit from the host's count (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:883`); the watch adds back only the deliveries of its own root (`Delivery.owned/2` filters on `repo_root`). A second repository's watch sees the room a delivery holds as free and starts a new change in it. The share between repositories (`coding-loop/FR-522`, `Limits.holders/1`) counts loops and limit waits, not decided answers.

## Evidence

- On 2026-12-07 the 217 loop host had 96 waiting runs whose ask carried a decision: 75 lagrange, 21 axonn.
- The machine limit was 10 of 10 loops, and new change starts took the free room.

## What Changes

- **The host's in-flight count includes every repository's live deliveries (`coding-loop/FR-2149`).** A watch counts each live `lagrange-answer-*` unit on its host once, whatever repository recorded it; its own deliveries count once, not twice.
- **Decided answers take the free room before a new start (`coding-loop/FR-2150`).** A watch starts no new loop into room a due delivery of any repository on the host is owed. The deliveries still start within their `answers` share; the due ones past it, and another repository's due ones, hold room that new starts may not take, so the next delivery takes it as soon as a share frees. A held start prints `waiting: N decided answers take the free slots first`. Starts take the room once no answer is due.

## Non-Goals

- Starting another repository's delivery from this watch; each watch still delivers only its own answers.
- Changing the order between waiting changes (`coding-loop/FR-1918`) or the machine limit.
- Raising the `answers` share or running deliveries past it: the share bounds the loop database's connections (`size-the-loop-database-by-its-run-units`); a host that wants more deliveries at once raises `answers` in its profile.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2149` and `coding-loop/FR-2150`.

## Metric

- Ticks in which a change started on a host while a decided answer on that host was due: not counted before; on 2026-12-07 96 decided answers waited while starts took the room. Target 0 a day, read from the tick's decision events (`answers_first` reasons against `loop_started` events of the same tick).

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (`in_flight/2`, `deliveries/4`, the room `decide/2` hands to starts, the wait line), `Lagrange.Loop.Delivery` (due answers of the host's other roots).
- No resource or migration.
