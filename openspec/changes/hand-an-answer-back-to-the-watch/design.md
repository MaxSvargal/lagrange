## Context

See proposal.md, Why. A parked run is a `TaskRun` in state `waiting` holding its `ask`; its ask has an inbox `Item` that `Decide.decide/4` locks, settles with the decision, and then applies an effect to. The default effect for a run is `Runner.answer/4`, which runs to the end of the run inline. The watch already starts each loop in its own transient unit (`Watch.unit/4`: `systemd-run --user --slice lagrange-runs.slice --collect`, restart properties, `mix lagrange.loop run ...`) and counts a unit as a live loop (`coding-loop/FR-262`). A failed turn that carries an answer leaves the run waiting with the answer in the log (`coding-loop/FR-250`).

## Goals / Non-Goals

Goals: an answer never starts agent work outside the slice and the limits; the person's text is never lost; one answer of 28 costs the person one second. Non-Goals: see proposal.md.

## Decisions

### D1. Recording is the whole effect of `decide` for a run

`Decide.decide/4` keeps its transaction. For `{:run, run, item}` the default effect becomes `:ok` with no `Runner.answer/4` call: the settled item (decision, `decided_by`, time) is the record, and the run is untouched, still `waiting`. `apply_effect/4` today closes the item of a run after the effect; here the item stays open and decided until the delivery ends, so `Inbox` keeps showing it and a second answer is refused as `already decided by NAME at TIME` as `coding-loop/FR-014` says. *Alternative:* a new `answered` state on `TaskRun`. Rejected: a state-machine edge adds a migration and a second place that says "answered"; the item's decision already is that fact and is read by `Decide`, `Inbox` and `Status`.

### D2. The watch delivers, in a unit

A tick's delivery pass reads waiting runs whose item has a decision and no delivery event, oldest decision first. For each, within the room the limit of loops leaves (`Limits.limit/1` less live loops and live deliveries), it starts `systemd-run --user --unit lagrange-answer-RUN --slice lagrange-runs.slice --collect ... mix lagrange.loop deliver RUN`, the same properties and passed environment as `Watch.unit/4`. `deliver` is a hidden task that reads the item's decision text and calls `Runner.answer/4` with the runner options the loop's profile gives. It takes a turn slot through the same `TurnSlots` the loop's turns use, so a delivery waits for a slot like any other turn. A `delivery_started` event is recorded with the unit's name; the unit is live while active. *Alternative:* the delivering command starts its own unit from `answer`. Rejected: the person's shell would then decide admission, and no tick would know the run's state after a crash; the watch is the one place that already counts live loops.

### D3. A failed delivery is retried, then asked again

`Runner.answer/4` ends a delivery in one of: the run converged, parked again (a new ask, a new item), failed, or `{:error, ...}` with the run still waiting (`coding-loop/FR-250`). Only the last is a delivery failure. The watch records `delivery_failed` with the text of the error, retries on a later tick, and after the orphan limit (`@orphan_limit`, 3) calls `Decide.undecide/2` and opens the item with the fault named, so a person answers again knowing why. `Runner.answer/4` records `answered` as today, so `unlanded/2` and the plan runs read what they read. A delivery whose unit died without an event counts as one failure through the reaper (`coding-loop/FR-381`).

### D4. No watch, no silence

A recorded answer waits for a tick. `answer` checks whether a watch unit is live (the same read `status` does) and, when none is, prints one more line naming `mix lagrange.loop watch` and that the answer is kept. It does not refuse: the user rule says to accept the input and let the next stage handle it.

### D5. The batch is a loop over D1

`answer --runs A,B,C TEXT` calls `Decide.decide/4` for each run in order and prints a line per run (recorded, already applied, refused with the reason). It exits 0 when every run was recorded or already applied, else 1 after trying all. `--cause` of `notice-a-loop-host-idle-behind-asks` resolves its members to run ids and calls the same loop. An empty `--runs` is a usage error.

### D6. A delivery has a begin bound and a wall bound (`coding-loop/FR-1976`)

A delivery can hang before its command runs: Mix starts `mix lagrange.loop deliver` by checking and compiling deps under the checkout's build lock, and on 2026-11-29 eight deliveries stayed there for two days after the lock's holder was gone (proposal, Evidence). No loop code holds that lock (`coding-loop/FR-509`), and OTP starts every port through `erl_child_setup`, forked at boot, so no child of a holder keeps Mix's lock socket open; which point inside Mix's start the waiter sat on cannot be told after the units were stopped. The platform therefore bounds the delivery, not Mix: `Delivery.deliver/3` records `delivery_began` before `Runner.answer/4`, and the watch stops a live delivery unit that has no `delivery_began` 15 minutes after its `delivery_started` (a whole compile under the contended lock took nine minutes on dev1, SCR-003 of `end-and-repair-parked-runs`), or any delivery that worked 180 minutes, its waits for a check seat not counted. The unit carries `RuntimeMaxSec` at twice the wall bound, because systemd cannot tell a wait from work (SCR-001 of `keep-a-waiting-runs-place-and-say-so`), so systemd ends it even without a watch. The end counts as a failure of D3, so the answer is tried again and the ask reopens after the third, and `Inbox.alert/3` keyed by the unit tells the orchestrator once. The trigger, deliveries that compile deps because the checkout's deps lag its lock, is `coding-loop/FR-741` and `FR-742` of `keep-the-loop-checkout-ready-before-a-command-runs`. *Alternative:* `TimeoutStartSec` on a `Type=notify` unit. Rejected: the delivery would have to notify systemd, and the begin point is a loop fact the watch already reads.

## Edge cases

- **Two answers at once:** one wins in D1's transaction, the other gets `already decided by NAME at TIME` (`coding-loop/FR-014`).
- **A watch restart between record and delivery:** the delivery pass reads the item, not process memory, so the next tick delivers.
- **A run parked again by its answer:** the new ask has a new item; the old one is closed when the delivery ends.
- **The base moved while the answer waited:** `Runner.answer/4` brings the base in as it does today (`bring_base/4`), so a longer wait only means one merge more.
- **Notifications lost:** the item and the `delivery_*` events are the record.
- **Wrong classification / stale mirror:** not in this path.

## Reuse record

- `Decide.decide/4`'s lock and `undecide/2`; `Watch.unit/4` and `Limits.slice/0`; `TurnSlots`; `Runner.answer/4` unchanged; `coding-loop/FR-250`'s kept answer; `Reap` for a dead unit.

## Risks / Trade-offs

- [An answer takes up to a tick longer to start] -> the next tick delivers it; the person no longer waits about 10 minutes on the shell (MEASURED 2026-11-15).
- [A script that read the exit code of `answer` as the run's outcome] -> it reads `status`/`log RUN`; the usage text and orchestrator skill say so.
