## Context

See proposal.md, Why. Read on base `3e5c412258`: the watch tick opens, revises and closes inbox items one change at a time; a same-ask hold lifts only by `resume --change`; the crash breaker counts loops before it compares code; `gc` keeps an interrupted loop row; the steward's rules read only `ask` rows.

## Evidence

- The tick profile and the inbox counts of 178 on 2026-12-11 are in proposal.md, `## Evidence`.
- `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:81`: `sync/3`, one read of the open items under a prefix.
- `packages/lagrange_loop/lib/lagrange/loop/spend.ex:107`: `lapse/2`, the window lift of a same-ask hold.

## Decisions

- D1. One read per prefix: `Inbox.sync/3` reads the open items once, opens the missing ones in one bulk insert, revises a changed reason and closes the rest in one atomic update. `Inbox.waits/2`, `Crashes.alert/4` and the watch's `orphaned:` items call it.
- D2. A usage-limit hold records its window's end as `until`; a hold placed before reads the window from its reason. Only a refusal naming a later window holds again.
- D3. Past the crash limit, a newest platform crash under other code than the watch runs, or under none named, starts the change once; a crash on that code keeps the breaker.
- D4. `gc` ends an interrupted loop only when its owner is gone and it holds no live lease, with an `orphaned` event `by: gc`, then reaps, as `mix lagrange.loop reap` does.
- D5. The steward reads `run_ended` and `orphaned` items as `item` rows only when a policy entry takes them; the host policy stays the owner's.

## Risks / Trade-offs

- [A loop row ended by `gc` whose runner comes back] -> the runner holds a lease while it runs, and a leased loop is never ended.
- [A retry on new code that crashes again] -> one start per code identity; the breaker holds after it.

## Forward review

### Related changes

- `restart-a-loop-that-crashed-on-the-platform`, `let-the-steward-answer-the-common-asks`, `alert-an-undelivered-answer-and-a-slow-watch-tick`, `compose-the-watch-tick-from-declared-passes`: open drafts left as they are.
- `coding-loop/FR-286` (same-ask hold), `coding-loop/FR-326` (crash alert), `coding-loop/FR-1653` (base conflict answer): kept; this change adds the lift, the retry and the item rules beside them.

### Options

Two-way door: each of D1 to D5 reverts on its own; the stores and items keep their shape.

### Load and time budget

One inbox read per prefix and tick instead of one or two per waiting change: on 178, 842 waits cost one read, not about 1700. The window lift is one read of active holds per tick.

### Complexity

`Inbox.sync/3` is linear in the open items under its prefix; `Spend.lapse/2` in the active loop holds; `Gc` close adds one lease query per interrupted loop.

### Resource bounds

No new table or file; an item, hold or loop row changes state in place.

### Recursion and re-entry

None: each tick reads and writes once per prefix; a second tick finds the items in sync and writes nothing.

### Failure and degraded mode

A failed bulk call raises with its errors, and the tick fails as it would on any store error; the next tick syncs again. A hold whose reason names no window stays until `resume --change`.

### Security and tenancy

Each read and write is filtered by `repo_root`; no new path or account.

### Public interface

New `Inbox.sync/3` and `Spend.lapse/2`; `gc` prints `closed: loop ID`; the steward's close rules `run_ended` and `orphaned`.

### Observability

A `lifted` event and a log line for each window lift; an `orphaned` event `by: gc` for each loop row `gc` ends; `closed: loop ID` in `gc`'s output.

### Second and third step

The host policy names the `run_ended` and `orphaned` close rules once the owner adds them.
