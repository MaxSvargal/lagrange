## Why

On 2026-12-11 the Lagrange loop on 178 started nothing for hours although 10 of its 12 slots were free. The orchestrator measured five causes, each in `## Evidence` of the design; the specs are silent on each, so the watch, the hold, the crash breaker, gc and the steward keep a change stopped that the platform could start again.

## Evidence

- A watch tick took 570 to 590 s. The tick profile on 178: `Lagrange.Loop.Inbox.waits/2` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:287` on base `3e5c412258`) was 43% of the tick. It calls `open/2` (a keyed read) and `revise/3` (a read of every open item) per waiting change, 842 open `wait` items, every tick. `Lagrange.Loop.Crashes.alert/4` (`crashes.ex:240`, `coding-loop/FR-326`) was 11%: one `Inbox.alert/3` per exhausted change, each a read of every open item.
- 42 changes stayed held by `held: N runs ... wait on the same ask: limit refused ... until 2026-12-10T13:00Z` (`packages/lagrange_loop/lib/lagrange/loop/spend.ex:72`, `coding-loop/FR-286`): the window passed and the hold, lifted only by `resume --change`, stayed.
- 197 crash breakers (`UndefinedFunctionError ... module not available`, from the code reloads of 2026-12-06 to 2026-12-08) stayed open after the code changed: `Crashes.decide/4` returns `:exhausted` on the loop count before it compares the code identity (`crashes.ex:206`).
- The `loops` table held 312 Lagrange and 134 RESHER rows with `finished_at` null whose runs ended long ago. `Gc.plan/3` names them `interrupted` and `gc` keeps them (`gc.ex:563`, `lagrange.loop.ex:2436`).
- The orchestrator inbox held 842 `wait`, 633 `run_ended`, 234 `notice` and 42 `orphaned` open items. The steward reads only stream rows (`steward.ex:360`) and its rules take only `ask` rows of a run (`steward.ex:713`), so no rule reaches a `run_ended` or `orphaned` item.

## What Changes

- **One read per tick (`coding-loop/FR-10010`).** `Inbox.sync/3` keeps the open items under a key prefix to a wanted list: one read, the missing ones opened in one insert, a changed reason revised, the rest closed in one update. `Inbox.waits/2`, `Crashes.alert/4` and the watch's `orphaned:` items use it.
- **A usage-limit hold lifts at its window (`coding-loop/FR-2259`).** A same-ask hold whose ask is a usage-limit refusal records the window's end as its `until`; each tick lifts such a hold once that time passed (read from the reason for a hold placed before), with a `lifted` event and a log line. Only a refusal naming a later window holds the change again.
- **A crash breaker retries once on new code (`coding-loop/FR-2260`).** Past the crash limit, a newest platform crash recorded under other code than the watch runs (a new build or a new pin), or under none named, starts the change once; a crash on that code keeps the breaker.
- **gc ends dead loop rows (`coding-loop/FR-2261`).** An interrupted loop (no live owner) that holds no lease ends `failed` with an `orphaned` event `by: gc`, as `mix lagrange.loop reap` ends one, and its open runs are reaped.
- **The steward closes run_ended and orphaned items by rule (`coding-loop/FR-2262`).** The pass reads the open `run_ended` and `orphaned` items of the loop repositories its ask rows name as `item` rows when an entry takes them; the close rules `run_ended` and `orphaned` close an item once its change landed or a later loop of it started, and a `run_ended` item of a loop that parked no ask also once an `orphaned` item carries it. Base conflicts keep the existing `base_conflict` answer rule (`coding-loop/FR-1653`); a host policy that names it answers them.

## Non-Goals

- Editing the host's steward policy (`/etc/lagrange/steward.exs`): it is the owner's; the hand-back names the entries to add.
- The 234 `notice` items: `Lagrange.Loop.Settle.close_stale/3` already closes a notice past its time.
- Related open changes stay as they are: `restart-a-loop-that-crashed-on-the-platform`, `let-the-steward-answer-the-common-asks`, `alert-an-undelivered-answer-and-a-slow-watch-tick`, `compose-the-watch-tick-from-declared-passes`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-10010` and `coding-loop/FR-2259` to `coding-loop/FR-2262`.
