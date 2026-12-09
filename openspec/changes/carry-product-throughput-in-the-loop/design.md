## Context

The RESHER loop on 178 is to carry the product's throughput: 200 tasks a day is the owner's goal. On 2026-12-07 it closed almost nothing, and RESHER main got one task tick. The figures below come from the loop unit's journal on 178, 02:53 to 16:07 +03:00, read-only (`resher-loop-journal.txt`, 8802 lines). That journal holds the watch's tick lines, the changed waiting lines and the settle events. It holds no task commits and no landings; those come from RESHER main, as the owner counted them.

## Evidence

MEASURED 2026-12-07, RESHER loop watch on 178. "Running" is the changes in the tick's `started` list, "new" the changes that joined it in the hour, "tick" and "withdraw" the means of the tick line's `tick=` and `withdraw=`. The wait columns count the 182 to 184 waiting changes by their own line at the hour's end. "behind 8 roots" is the changes whose line is `waiting on` another change.

| Hour | Ticks | Tick s | Withdraw s | Running max | New | Waiting | Behind 8 roots | Ask: blocked or SCR | Held, read as ask | Loop failed | Path lock | Migration lock | Paused | Other |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 02 | 3 | 86 | 0.3 | 1 | 1 | 183 | - | - | - | - | - | - | - | - |
| 03 | 26 | 76 | 0.3 | 3 | 2 | 183 | - | - | - | - | - | - | - | - |
| 04 | 24 | 77 | 0.3 | 3 | 2 | 183 | - | - | - | - | - | - | - | - |
| 05 | 0 | watch down 04:58 to 06:35 (`mix.lock` mismatch, then no SAT solver) | | | | | | | | | | | | |
| 06 | 10 | 95 | 0.4 | 4 | 7 | 183 | 144 | 15 | 5 | 11 | 0 | 0 | 2 | 6 |
| 07 | 26 | 80 | 0.3 | 1 | 1 | 183 | 144 | 15 | 5 | 11 | 2 | 0 | 0 | 6 |
| 08 | 27 | 65 | 0.3 | 1 | 3 | 183 | 144 | 15 | 5 | 12 | 0 | 0 | 2 | 5 |
| 09 | 29 | 64 | 0.3 | 2 | 4 | 184 | 144 | 15 | 5 | 12 | 0 | 0 | 2 | 6 |
| 10 | 10 | 78 | 0.3 | 2 | 0 | 184 | 144 | 15 | 5 | 12 | 0 | 0 | 2 | 6 |
| 11 | 4 | 570 | 484 | 1 | 2 | 183 | 137 | 15 | 6 | 12 | 1 | 4 | 2 | 6 |
| 12 | 6 | 549 | 476 | 1 | 1 | 184 | 137 | 15 | 6 | 12 | 9 | 0 | 0 | 5 |
| 13 | 5 | 587 | 516 | 1 | 2 | 182 | 137 | 15 | 7 | 12 | 5 | 0 | 1 | 5 |
| 14 | 5 | 685 | 611 | 1 | 3 | 182 | 137 | 15 | 10 | 12 | 1 | 0 | 2 | 5 |
| 15 | 6 | 539 | 488 | 1 | 1 | 182 | 137 | 15 | 11 | 12 | 0 | 0 | 2 | 5 |

Columns 06 onward start at the first full waiting listing (06:43, 183 lines). Before it the journal printed only changed lines. "Other" is stalled loops, loops the host ended, a person's item and one line the watch could not classify. Tasks closed on RESHER main that day: 1, as the owner counted. Landed through the loop: 0 lines `waits in the land queue`, and no landing event in the journal. Settle escalations: 2, at 08:24 (`195` unclassified) and at 15:15 (`113` needs_person).

The roots behind the dependency waits, at 16:07. A change counts once per root it reaches.

| Root | Behind it | Its own wait |
|---|---|---|
| 08-add-notifications-and-integration-framework | 115 | run held, shown as "waits on its ask: the run waits with no recorded ask" |
| 15-build-print-forms-engine | 113 | needs_person: task 11.3 needs a contract move and a prepush on a host with chromium, qpdf and poppler |
| 14-define-price-types-and-prices | 109 | paused for the rs-1207 lane, and cited open in task 4.2 |
| 91-build-parity-harness-with-1c | 105 | loop ended failed 2026-12-06T19:24Z; waits for `resume` |
| 154-declare-access-once-and-derive-test-kits | 100 | SCR 004 filed, waits for its answer |
| 11-create-item-catalog-and-spreadsheet-import | 99 | missing_machine: a timing task that needs load under 8; the host sat near 35 |
| 151-move-onto-lagrange-platform | 61 | loop ended failed 2026-12-07T03:41Z; waits for `resume` |
| 36-post-sales-returns-and-corrections | 24 | run held, shown as an ask |

The run time a change spent waiting, by cause, over 06:43 to 16:07 (9.4 h): the 137 to 144 changes behind those roots waited all of it. 5 to 11 held runs waited all of it, named as asks. 12 failed loops waited all of it for a person's `resume`. Path and migration locks held 1 to 9 changes for one or two hours each. Account limits: no limit wait in the journal (`limit_wait: 1800` in the config line, no `limit` hold or line). Gates: 2 runs stopped at the gate's 3600 s wall time (`152`, `231`).

The tick: before 11:00, the named phases took under 1 s of a 64 to 95 s tick. From 11:00, `withdraw` took 476 to 611 s. That was the restart at 11:00 onto the code of `hold-only-the-tasks-a-dependency-touches`; the profile on the tick line reads `Lagrange.Loop.Inbox.withdraw/3=80..90%` and `Gatehouse.OpenSpec.Roadmap.build/3=1..3%`. The watch's own roadmap build at 1 to 3% of a 550 s tick is 6 to 16 s. About 25 runs wait, and 476 s / 25 = 19 s per run: one roadmap build per run.

The wait lines: the longest record of one tick was 1,539,689 bytes. The 08 → 13 → 16 → 17 → … chains were spelled again under each sibling.

## Decisions

### The roadmap goes to the withdraw from the tick

`Watch.ticked/3` already builds `Roadmap.build(view, settings)` for the tick. The withdraw reads the same `view`, so it takes that roadmap: `Inbox.withdraw(root, view, roadmap: roadmap)`. `Tasks.pick/3` passes `:roadmap` on to `Ready.held/3`. A caller with no roadmap (`status`, `inbox`) gets one build per withdraw, never one per run. Alternative: cache the roadmap per tree and commit in `Roadmap.build/3`. Rejected, because a tree under `view` is rewritten between ticks and the key would have to be its content.

### The wait line keeps one `seen` set across siblings

`blockers/4` already stopped on a change in `seen`, but `seen` held only the path from the root, so siblings expanded shared dependencies again. `seen` now runs through `Enum.map_reduce/3`: the first mention spells the chain, and a later one names the change only. The short forms (a draft, an ended loop, a held or asking run) stay on every mention, because each is one clause.

### A held run is read from its `held` verdict

`Blocked.held/1` already gives the waiting runs with no ask whose last `verdict` is `held`, with the hold. That is the only source of a hold's target, so the watch reads it once per tick and names the hold. A waiting run with no ask and no `held` verdict keeps the line of `coding-loop/FR-2105`.

## Spec citations

- Withdraw: `coding-loop/FR-248` (withdraw at each tick), `coding-loop/FR-1946` (superseded asks), `verification/FR-9123` and `coding-loop/FR-2104` (held tasks, the code that added `Ready.held/2`).
- Wait line: `coding-loop/FR-271` (a waiting change names its root cause), `coding-loop/FR-1945` (a loop ended with open tasks names its asks).
- Holds: `coding-loop/FR-779` (a wait holds with no ask), `coding-loop/FR-885` (the load hold), `coding-loop/FR-1931` (a settled ask becomes a hold), `coding-loop/FR-2105` (a blank ask is named).
- Load and seats: `coding-loop/FR-1922` (a new turn starts only while the servers have room).

## Open

- **Failed loops wait for a person.** 91 and 151 hold 105 and 61 changes. Options: (a) keep `resume` by hand; (b) start a failed change again once on the next base commit, then wait for `resume` (recommended, by the user rule: a repairable stop should not wait for a person); (c) retry with a backoff.
- **Held runs that never lift.** 08's hold target is in the loop database on 178, not in the journal. With this change the line names it. If it is `change:14-...`, the lane pause on 14 is the real root of 115 changes.
- **Task 3.8 of 11 needs load under 8 on a 64-core host.** That is the task's own wording, a RESHER text fix.

## Host

The watch unit failed to start from 04:58 to 06:35 on `lock mismatch` for `lagrange` and then on `No SAT solver available`, and from 10:26 to 10:39 on `LagrangeTestKit.Env.overrides/0 is undefined`: 1 h 50 min with no tick. The orchestrator converges RESHER's checkout with `mix deps.get` after each pin move of `lagrange` before it restarts the unit. No setting of this change needs a host convergence.

## Risks

- A wait line now names a repeated change without its chain. A reader finds the chain at its first mention in the same line.

## Forward review

### Related changes

- `hold-only-the-tasks-a-dependency-touches`: added `Ready.held/2`, whose per-call roadmap build this change passes in. Required, already on main.
- main's `26ec6261a` and `657ab5f09` (217's tick, 2088 s): one pick per change and one roadmap per withdraw. The merge keeps both, and `withdraw/3` reads the tick's roadmap when given (`coding-loop/FR-2233`).
- `grade-staging-outside-the-watch-tick`: the staging hold seen all day. Independent.
- `keep-every-startable-change-running-and-alert-every-silent-stop`: `coding-loop/FR-2105` names a blank ask. This change names a hold before falling back to it.

### Options

Two-way door: an optional argument, a line's wording and one fold.

### Load and time budget

One roadmap build per tick instead of one per waiting run: about 19 s per run on RESHER, about 476 s per tick at 25 waiting runs.

### Complexity

Withdraw: O(waiting runs) picks over one roadmap. Wait line: O(changes + edges) per line, from exponential in the depth.

### Resource bounds

A wait line is bounded by the open changes and their edges.

### Recursion and re-entry

`blockers/4` recurses only into a change not yet in `seen`, and `seen` grows on every recursion, so it ends.

### Failure and degraded mode

No roadmap given: one is built, as today but once. A held run with no `held` verdict: the line of `coding-loop/FR-2105`.

### Security and tenancy

n/a: the loop's own records on one machine.

### Public interface

`Ready.held/3` and the `:roadmap` option of `Tasks.pick/3` and `Inbox.withdraw/3`, all compatible. The wait line's wording for a held run.

### Observability

The tick line's `withdraw=` shows the saving. A held run's line names its hold.

### Second and third step

Restart a failed loop once on the next base commit (design.md, `## Open`). Pass the tick's roadmap to the other per-change readers (`Lagrange.Loop.Delivery`).

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex` (`ticked/3`, `blockers/4`, `ended_with_open_tasks/4`), `packages/lagrange_loop/lib/lagrange/loop/inbox.ex` (`withdraw/3`), `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` (`held/3`), `packages/lagrange_loop/lib/lagrange/loop/blocked.ex` (`held/1`).
