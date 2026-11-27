## Why

The owner asked on 2026-11-24: "fix every loop bug and make it run like a clock". On 2026-11-24 the RESHER loop for change 226 stopped task 1.1 with "Slot /home/dev1/loops/_loop/slots/resher-95382337/2 is in use by two coder sessions at once" (event 21808 in `lagrange_loop_dev1`). The second session, a dev2 `claude` process started through `lagrange-as`, was the coder turn of another loop, RESHER change 182, running in the same slot. Two loops shared slot 2 for 7 hours 15 minutes and then a third took it from under a live turn (MEASURED 2026-11-24, rows in design.md `## Evidence`).

The cause is not a stale lock after a killed turn and not a pid check that failed: the code has no pid check yet. It is two unguarded returns of one slot, on main 526adf831:

- `Gc.plan/3` frees a slot whose owner loop has an outcome and no run in state `running` (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:63-69`, `packages/lagrange_loop/lib/lagrange/loop/gc.ex:375-376`), and the watch applies that plan every tick (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1511-1522`). An answer takes its slot first (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3176-3190`, through `Slot.take/2`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:87-103`) and marks the run `running` only after the restore and the prepare (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2985`). In that window a refused loop's slot looks free, and the tick returns it (`coding-loop/FR-587` says gc leaves an answer's slot through its turn; the code does so only after `:resume`).
- The return at the end of an answered turn is `Gc.return_slot(root, worktree, loop.base)` with no look at the owner file (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2992`), while the return at the end of a loop checks it (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:446-448`). `Gc.return_slot/3` itself resets, detaches and removes the owner file of whoever holds the slot now (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:302-322`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:211-217`).

Nothing reads the owner file before a turn starts, so a loop whose slot was taken from it starts its turn in the other loop's tree (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:298-299` is read only at a loop's start).

The approved `prune-and-rebuild-stale-loop-slots` (`coding-loop/FR-746`) names the symptom ("a slot changes hands only when its turn is gone") and plans a process check of `/proc/<pid>/cwd` (`openspec/changes/prune-and-rebuild-stale-loop-slots/design.md:37`). That check cannot see a turn run as another account: as `dev1`, `ls -l /proc/<dev2 pid>/cwd` answers `Permission denied` (MEASURED 2026-11-24), and the loop runs its turns as `dev2` through `lagrange-as` (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:14-18`). Built as designed, it would call every dev2 turn's slot free.

### Open changes matched

- `prune-and-rebuild-stale-loop-slots` (main, approved, not built, `coding-loop/FR-746`): the owner read before each turn and commit (its task 2.2) stays there and is not repeated here. This change gives the check its liveness source (a hold file the loop's own process writes, `coding-loop/FR-837`) and removes the two returns that clear a slot under a live turn (`coding-loop/FR-835`, `coding-loop/FR-836`), which FR-746 does not touch.
- `free-the-slots-parked-loops-hold` (main, approved, `coding-loop/FR-587`): states that an answer takes a slot and gc leaves it; the window above breaks that sentence.
- `answer-in-a-slot-no-other-run-holds` (main, approved, `coding-loop/FR-668`): a second answer of one loop; not another loop's use of the slot.
- `run-loop-turns-as-the-worktree-owner-and-add-a-loop-operator` (main, approved): who owns the turn's files; not which loop owns the slot.
- `admit-trains-and-lane-worktrees-by-their-lock` (`draft/autom-1124`) and `park-a-loop-whose-slot-will-not-clean` (`draft/loopbugs-1124`): lane and train worktrees, and a slot that will not clean. Neither touches the owner file.

## What Changes

- **A slot is returned only by the loop its owner file names** (`coding-loop/FR-835`). `Gc.return_slot/3` takes the asking loop, returns the slot only while `Slot.owner/1` names it, and otherwise changes nothing and records `slot_return_refused`. The end of an answered turn and the sweep of `Gc.apply/3` pass their loop.
- **A slot is held while the process that took it lives** (`coding-loop/FR-836`). `Slot.take/2` writes `<slot>.hold` (pid and start time of the taker); `Gc.plan/3` lists no slot whose taker lives, so an answer's slot is held from its take, not from `:resume`.
- **A slot's liveness comes from its hold file** (`coding-loop/FR-837`). `Slot.live?/1` finds the taker by `ps -p` and its start time, never by the cwd of a process of another account.

## Non-Goals

- The owner read before a turn and a commit, and the named error of a loop that lost its slot: `coding-loop/FR-746`, task 2.2 of `prune-and-rebuild-stale-loop-slots`.
- Repairing the owner files of live pools by hand: this change adds no migration, and a hold file is absent for a slot taken before the deploy, which `gc` then judges by the store as today.
- Changing the pool size, the take lock or the answer's choice of slot.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-835` to `coding-loop/FR-837`, the owner check at return, the hold file and the liveness rule.

## Metric

- Loops that ran a turn in a slot another loop held, from the store: 2 on 2026-11-24 (182 and 6518486f in RESHER slot 2, MEASURED 2026-11-24 in design.md). Target 0 in the first 7 days after the deploy; every `slot_return_refused` event is a return the guard stopped and is listed by task 3.1.

## Impact

- App: lagrange_loop.
- Code: `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (`take/2`, `return/2`, `live?/1`), `packages/lagrange_loop/lib/lagrange/loop/gc.ex` (`return_slot/3`, `plan/3`, `apply/3`), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (the two callers of `return_slot/3`).
- Tests: new `packages/lagrange_loop/test/lagrange/loop/slot_return_owner_test.exs`, `slot_hold_test.exs` and `slot_live_test.exs`.
- Operator: a `slot_return_refused` event in the journal says a loop tried to return a slot that is not its own; nothing else changes for a person.

## Consumers

- None in code: the change is inside the loop runner. Every product loop on a pooled host gets it with the next Lagrange pin.
