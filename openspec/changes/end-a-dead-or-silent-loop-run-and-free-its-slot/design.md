## Context

The watch has two passes that end a run: `orphans/3` (`coding-loop/FR-301`) for a loop whose owner is gone or whose key lapsed, and `ended_units/4` (`coding-loop/FR-1963`) for an active run unit whose loop already ended or recorded nothing for `limit_wait` seconds with no agent process. Both record `orphaned` and end the loop `failed`. `Reap.reap/1` then keeps the open run's tree under its ref and parks it on the orphan ask (`coding-loop/FR-381`), which the watch answers once, and `warm/3` gives the slot back with the parked work kept (`coding-loop/FR-587`). The slot line of `coding-loop/FR-588` counts a holder as running while its loop row has no outcome.

## Decisions

### D1: reuse `failed` with `orphaned`, add no outcome

A `lost` outcome would need every reader of outcomes to learn it: the retry rule of `coding-loop/FR-381`, the orphan count of the unit retries (`orphan_limit/2` in `Watch`), `Gc`, `Status` and `LoopMove`'s moves. The ends of this change are orphans by those rules already, so they reuse that path, and the `run_ended` item carries the reason.

### D2: the silence bound overrides only the load hold

The load hold is host wide and lifts only when the servers have room, so it says nothing about one run. A usage-limit wait names its own `limit_until`, so it still excuses the run until then. The bound is `silent_stop_after:`, derived as four times `limit_wait`, which is the turn bound `coding-loop/FR-1963` names. The derived 7200 s lies past the load wait of `coding-loop/FR-885`, whose half-hourly `turn_waiting` events (`coding-loop/FR-884`) keep a waiting run from going silent once that change lands. An agent process in the unit's control group still counts as progress.

### D3: one item per ended run, keyed by the loop

`Inbox.alert/3` opens an item once per key, so a run ended twice by two passes, or seen on later ticks, opens one item. The item goes to the orchestrator, as `delivery_bound` does for `coding-loop/FR-1976`.

### D4: scenario S1 of FR-1980 holds on the base

The base already ends a run whose unit is not active, keeps its work and frees its slot in one tick. The refusal of 2026-12-02 counted the units before the next tick ended their loops. FR-1980/S1 pins that path, from a slot holder whose unit stopped to the free slot line, so a regression shows as a red test rather than as a full pool.

### D5: a broken slot is moved aside, not removed

A slot directory with no `.git` may still hold a parked run's files, so the watch renames it to `<slot>.broken-<unix time>` in the pool directory and does not delete it. The next take finds no directory at the slot's path and adds the worktree again (`Slot.switch/4`). The move is keyed by the new path, so a slot that breaks again later opens a new item. A return that raises for any other reason is handled the same way: the files are kept, the slot frees, and the tick goes on.
