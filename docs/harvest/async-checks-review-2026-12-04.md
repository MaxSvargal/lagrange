# Async checks review: the Lagrange loop on 217, 2026-12-04

Read-only review against the owner's rule (2026-12-04, translated): "Checks must be fully asynchronous to development and must not interfere with each other in the loop. Checks do not slow down later work in ANY way. When tasks have finished their work and entered the train, their places are immediately taken by the next tasks, even when those depend on unverified ones. There must be zero idle time between one task and the next."

Sources: the loop database `lagrange_loop_loop` on 217 (tables `events`, `loops`, `task_runs`), the run logs under `~/loop-logs` and `~/loops/_loop/turns`, the watch log `~/loop-logs/lagrange-watch-1202.log`, and the code at `03d420fc37` (server/main). Every figure is the last 24 h of the Lagrange loop unless it says otherwise. 217 has 16 cores and 6 slots (`~/loops/_loop/slots/lagrange-791e6889`), so a day holds 144 slot-hours.

## 1. Verdict

The rule is not true anywhere in the loop. Every check runs inside the slot that coded the task, and the slot waits for it.

| Use of the 144 slot-hours (24 h) | Hours | Share |
|---|---|---|
| Coder turns (98 turns, median 405 s) | 18.5 | 12.8% |
| Per-task precommit in the slot (186 runs) | 20.3 | 14.1% |
| Finish prepush in the slot (11 runs) | 11.7 | 8.1% |
| Start check before the first task (61 runs) | 4.7 | 3.3% |
| Turn waits on machine load (20 turns) | 4.6 | 3.2% |
| Prepare (146 runs) | 2.3 | 1.6% |

Checks held a slot for 36.7 h against 18.5 h of coding: two hours of waiting per hour of work. One closed task (36 closed) took 2,513 s on average: 1,025 s of coder (41%), 990 s of in-task gates (39%, median 726 s) and 498 s of other waits (20%). A start check (280 s on average) and the change's finish prepush come on top.

## 2. Timeline of one task: loop `dc460ede`, slot 1

Change `keep-coding-while-the-train-proves`, 07:52:50 to 10:56:09 UTC, 10,999 s in the slot.

| # | From | To | s | What | Idle? | Cause |
|---|---|---|---|---|---|---|
| 1 | 07:52:50 | 07:58:45 | 355 | prepare the slot worktree | idle | `prepared.ex:16`, cold worktree |
| 2 | 07:58:45 | 07:59:14 | 29 | start check, precommit on the base tree | idle | `runner.ex:2058`, `start_check/2` at `runner.ex:2313` |
| 3 | 07:59:16 | 08:25:42 | 1,586 | coder turn, task 1.1 | work | |
| 4 | 08:25:52 | 08:40:13 | 859 | per-task precommit, red (lint and harness steps, filed as harness:network) | idle | `checked/7` at `runner.ex:2888`, `run_check/2` at `runner.ex:2450` |
| 5 | 08:40:14 | 08:50:08 | 594 | rerun of the same tree, red; parked on harness:network | idle | `gated/4` at `runner.ex:2531` |
| 6 | 08:50:50 | 09:03:31 | 760 | start check for 2.1 after base_merged | idle | `runner.ex:2058` |
| 7 | 09:03:31 | 09:05:04 | 93 | turn waits, "load 20.5" | idle | `Room.machine/1`, `room.ex:39`, via `account_turn/3` |
| 8 | 09:05:04 | 09:06:54 | 110 | coder turn, task 2.1; stops: "2.1 depends on 1.1, not on branch" | work | |
| 9 | 09:06:54 | 09:07:28 | 34 | per-task precommit | idle | `runner.ex:2888` |
| 10 | 09:07:49 | | | 2.2, 3.1, 4.1, 4.2 held after:1.1 | lost work | `run_tasks/3` at `runner.ex:795`, `settle.ex:260` |
| 11 | 09:07:49 | 09:10:22 | 152 | start check for 4.3 | idle | `runner.ex:2058` |
| 12 | 09:10:22 | 09:14:51 | 269 | coder turn, task 4.3 | work | |
| 13 | 09:14:53 | 09:22:33 | 458 | per-task precommit, red on gate_tree | idle | `runner.ex:2450`, finding at FR-1646 |
| 14 | 09:22:33 | 10:08:23 | 2,750 | repair turn waits on load ("load 22.2", "20.1") | idle | `room.ex:39`, `accounts.ex:27` (`@load_wait` 7,200 s) |
| 15 | 10:08:23 | 10:43:18 | 2,095 | repair turn, task 4.3 | work | |
| 16 | 10:43:18 | 10:54:06 | 646 | per-task precommit, green | idle | `runner.ex:2888` |
| 17 | 10:54:22 | 10:56:09 | about 209 | close, code_moved, exit 75, slot_returned | idle | `runner.ex:3922` |

Work 4,060 s (37%). Idle 6,939 s (63%): start checks 941 s, per-task precommits 2,591 s, load waits 2,843 s, prepare 355 s, close 209 s. The next loop took slot 1 at once; the four held tasks never ran. The answer to the parked run then failed to find a slot from 11:11 to 12:24.

Corroboration, loop `6a8e0c20` (`bring-the-kernel-back-under-its-serial-target`, slot 1, 00:01:38 to 02:04:23): coder 2,756 s against gates of about 3,950 s (start check 461 s; task 1.1 red on task_ledger and source_rules, 617 s, then green 1,697 s; 1.2 702 s; 2.1 428 s). Its answer waited 92 min for a slot (`answer_slot_timeout` 3 times) until the change was settled stale.

## 3. Where a slot, a start or a dependent waits

| # | Code | Waits for | 24 h on 217 |
|---|---|---|---|
| W1 | `runner.ex:2888` `checked/7`, `runner.ex:2920` `ticked_check/4`, `runner.ex:2450` `run_check/2` (FR-003, FR-1601) | the per-task precommit, in the slot, after every turn | 186 runs, 20.3 h; green median 370 s, p90 901 s; red median 617 s, p90 1,901 s |
| W2 | `runner.ex:2531` `gated/4` and `runner.ex:2562` `under_budget/2` (`@load_limit` 60 min at `runner.ex:2560`) | a rerun after a `:load_red`, polling the load every 5 s | in W1's figures; 38 "precommit waits for a heavy run" lines in run logs |
| W3 | `gate.ex:293` `yielding/3`, `gate.ex:45` (`@yield_limit` 30 min); called at `runner.ex:248` (FR-673) | a heavy run on the machine, before a light check starts | inside W1 |
| W4 | `gate.ex:155` `check/4` with `.gatehouse.exs:246` `ci: [first: true, seats: [check: [host: "check"]]]` | nothing, it fails: the loop user on 217 has no `check` alias and no key 178 accepts | all 197 routed gate runs ran on 217; 151 say "Could not resolve hostname check" |
| W5 | `runner.ex:2058`, `runner.ex:2313` `start_check/2` | a precommit of the base tree before the first task and after each tree change | 61 runs, 17,057 s, median 41 s, up to 760 s; 21 reused |
| W6 | `room.ex:39` `machine/1` (load at or over 16 cores), `room.ex:55` `ci/1` (seats at 90%), placed as the loop-wide hold `load:<turns dir>` at `load_admission.ex:33`, asked for every turn at `accounts.ex:256`, read by the watch at `watch.ex:1034` and `watch.ex:2405`; past `accounts.ex:27` (`@load_wait` 7,200 s) the run is held at `runner.ex:4513` | the machine's 1-minute load, which the checks of W1, W5 and W7 make | 20 turns waited 16,739 s, median 352 s, max 2,749 s; 32 `turn_waiting`; hold at 14:40 "load:/home/loop/loops/_loop/turns: set by loop: waiting: load 26.9 over 16 cores"; the load counts every gate on the host, so checks stop new coding turns |
| W7 | `runner.ex:889` `finish/3`, `runner.ex:1252` `graded/4` (FR-640, FR-641, FR-252) | the finish prepush, in the slot; a heavy seat (1 per product, `heavy_run.ex:766`) | 11 runs, 42,049 s; red median 5,086 s, p90 11,107 s |
| W8 | heavy seat queue, `gate.ex:42` `@heavy_wait` 60 min | another prepush, a hand-back, an Axonn lane | gate logs: "waiting for mix prepush" 1,573, "for mix gatehouse.handback" 432, "for affected_platform" 360 |
| W9 | `runner.ex:1172` `Land.queued/5`, `land.ex:125`, `land.ex:150` (`Process.sleep` 1 s) | the lander reaching the entry, in the slot | 0 landed in 24 h; 1 land_red; main is 1,607 commits ahead of `green` |
| W10 | the build lock on `~/loops/lagrange/_build/dev`, `gate.ex:155` (FR-450) | another build | 28 "Waiting for lock on the build directory" in 11 run logs |
| W11 | `runner.ex:795` `run_tasks/3`, `waits_held/4` (FR-779), `settle.ex:260`, `blocked.ex:126` | a task commit of the same or another change reaching HEAD | held events, 7 days: 55 "an earlier task of X holds on a wait"; dc460ede lost 4 tasks |
| W12 | `watch.ex:1243`, `dependency_met.ex:1` (verification/FR-1293), `roadmap.ex:62` | a dependency ticked on main, not on its loop branch | 218 of 728 approved changes wait on an unmet dependency; status names commits "on branch loop/... and not yet in main" |
| W13 | a parked loop keeps its slot (`config.ex:124` `slot_wait_minutes` 30) | an answer | watch ticks "1 held by parked loops": 1,219 + 815 (a0248ef1), 443 (93079418); slot_wait 46, slot_timeout 6 |
| W14 | `watch.ex:2391` `unit_end/3`: a loop silent over `limit_wait` (1,800 s) with no agent process is stopped as orphaned | a gate that runs longer than 30 min: the gate writes no loop event and is not an agent process | loop `a0248ef1`: its 2.1 precommit ran 12:41:30 to 13:12:18 (30.8 min, local after the `check` route failed, load 22) and was stopped by SIGTERM; the run parked, the answer failed delivery 17 times from 13:15:30 to 14:17:54 (untracked file, compile, `index.lock`), took slot 4 at 14:18:36 and at 14:30:36 waited on load again (28.2) |

Cost of cheap lint reds inside W1: 23 of 33 reds failed only on task_ledger, source_rules, gate_tree, text, format or proposal_checks, and cost 23,533 s (6.5 h). Failing-step counts over all reds: task_ledger 22, source_rules 21, package_surface 10.

Asks and the base (coordinator's evidence, 2026-12-04 14:40, checked in the database): harness:network asks stay in the orchestrator inbox after the loop's later gates went green (`dc460ede` green at 10:54, `1a95cf0b` at 10:04), so stale asks hide real ones. `green` (`4e546820f`) is 1,607 commits behind main (`03d420fc3`), and the `red_base` item names the base red at `104cd987` since 2026-11-29: everything that waits for `green` or for a green base waits on a train that has not moved for five days.

CPU priority makes it worse. `prepush.slice.j2:6` and `heavy.slice.j2:6` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/`) set `CPUWeight=1000`; the loop units and their in-slot gates run in `lagrange-runs.slice` at the default 100. A check gets ten times a coder's CPU share, then W6 holds the coder because the check loaded the machine.

Not check waits, but slot losses on the same host: 73 of about 134 loops failed before taking a worktree (median 45 s): 32 "Untracked working tree file ... would be overwritten by merge", 25 "deps.get ash_sandbox ... fatal: not in a git directory".

## 4. Why the earlier changes did not deliver

| Change | State | Why it did not deliver |
|---|---|---|
| `keep-coding-while-the-train-proves` | approved, 0/8 | Waiting on others: `land-every-lane-through-one-queue` (2/10), `prove-landings-in-measured-batches` (0/14), `steward-the-loop-host-by-a-written-policy`. Design still waits: enqueue is opt-in, `loop: [land: [enqueue: true]]` default false (its spec.md:5, :15); design.md:28 and :99 keep the per-task check synchronous; the speculative train is out of scope (proposal.md:60). Its FR-558 lets a dependent start only once the dependency is queued. Parked: its own run dc460ede parked on a misclassified harness:network red. |
| `park-a-loop-while-its-gate-runs` | approved, 0/12 | Never started. Design still waits: the slot is given back only for long or remote gates (proposal.md:63); no `gating` state exists in the code. |
| `free-the-slots-parked-loops-hold` | approved, 4/6 | Built (`slot_wait_minutes`, `slot_returned`), but scoped to person asks; design.md:26 makes the gate seat a non-goal. Open 4.1 (gates) and 4.2 (measure). |
| `spend-the-prepush-on-what-changed` | approved, 11/13 | Adds a wait: the prepush waits while the load is over `PREPUSH_START_LOAD` (its deployment spec.md:5). |
| `admit-every-gate-run-through-one-seat` | approved, 5/8 | Waiting on `declare-gatehouse-settings-in-one-schema` (0/9) and `give-every-repository-one-gate-ladder` (0/19); SCR 001 proposed. Design still waits: "Every run that waits ... SHALL wait in the one ticket queue" (specs/gates/spec.md:45). |
| `run-fewer-quieter-gates-within-a-budget` | approved, 0/13 | Too broad, partly superseded. |
| `carry-the-train-bridges-verbs`, `publish-a-loop-state-commit-on-its-parents-pass` | approved, 0/5 and 0/2 | Plumbing or off target, and both wait on unbuilt changes (`keep-one-train-in-flight` 2/14). |
| `retry-a-run-parked-on-a-machine-fault` | approved, 3/8 | Waiting on two changes; 3 SCRs. |
| `answer-a-parked-run-when-the-base-changes-its-change` | archived 2026-12-04 | Narrow: one park cause. |
| `start-work-by-server-load-only` | draft, code shipped in `ea5199f7ef` | Implemented without approval, and the design still waits: a turn waits while 217's load is at or over its 16 cores, and 217 sits at 28 to 32 because the checks run there (W4). |
| `build-and-test-only-on-the-check-host` | draft | Implemented but not wired on 217: `.gatehouse.exs:246` names host `check`; 217's `/etc/ssh/ssh_config.d/lagrange-fleet.conf` names only `178.172.172.255`, there is no `/etc/lagrange/heavy-seats.exs`, and `gate@`, `admin@` and `loop@178.172.172.255` all refuse the loop user's key ("Permission denied (publickey)"). 178 has 64 cores at load 44 to 50. |

The common cause: every change kept the per-task check synchronous (FR-003 "After each coder turn the run's check SHALL run ... in the worktree") and treated the slot as the place a change waits. They moved waits between queues; none removed the wait from the slot. The living specs still demand it: coding-loop FR-003 (`coding-loop/spec.md:266`), FR-004 (:283), FR-640 (:2734), FR-641 (:2746), FR-729 (:2583), landing FR-252 (`landing/spec.md:207`), loop-resources FR-673 (`loop-resources/spec.md:325`), verification FR-1293 (`verification/spec.md:1786`).

## 5. Target design

- **A task ends at its commit.** After the coder's turn the loop commits the task (with the cheap lint of the next bullet), records `closed`, pushes the loop branch to the mirror, and starts the next task in the same slot. The per-task precommit runs against that commit on check capacity, never in the slot. No start check: the base is main, and main's own check is the train's.
- **Cheap lint before the commit.** task_ledger, source_rules, gate_tree, text and format run on the changed files in under 5 s in the slot, and the loop fills the ledger lines it can (Fault-injection, Caught-by) from the turn. This is the only check that holds a slot, and it holds it for seconds.
- **A red is fixed forward.** A red verdict on task commit C becomes a fix task at the head of the change's queue, with C's findings. The next turn in that change takes it. A fix that is red twice reverts C on the loop branch with a commit and opens the task again. Coders on other changes never stop.
- **Dependents start on the unverified tip.** A dependency with a pushed, handed-back branch is met for starting, red or unqueued; the dependent is cut from the merge of its heads onto the base (`runner.ex:2303` `cut_from_dependency` exists) and moves forward when the dependency lands, is repaired or is dropped, a conflict becoming a repair task (`coding-loop/FR-2020`, `FR-2021`). It lands only after its dependency.
- **The finish leaves the slot.** When a change's last task closes, the loop enqueues the branch in the land queue and returns the slot. The finish prepush runs in the train on check capacity. A red train bisects by entry (`coding-loop/FR-456`), lands the green part and turns the culprit into a fix task of its change.
- **Checks run on separate capacity, below coders.** On 217, which this project's loop uses alone, checks run in their own slice at a lower `CPUWeight`, a `CPUQuota` of three quarters of the cores and nice 10, so a quarter of the cores is always the coders'. A check host, when one is wired, takes them first. No coder turn waits on load a check made: the turn hold reads swap growth only.

What stays safe:
- Nothing reaches main unchecked: the train still proves every entry before main moves, and `green` still moves only on a green prepush (standing permission 4).
- No work is lost: every task commit is pushed to the mirror before the next task starts; a revert is a commit, never a reset.
- Tenant data is untouched: the change is in the loop, the gates and the host roles; product code and data paths are not in scope.
- A red is bounded: a task commit with a red verdict blocks only its own change's landing and its dependents' landings, never their coding.

## 6. Plan, ranked by slot idle removed per unit of work

Figures are per day for the Lagrange loop on 217, from section 1 and 3.

| # | Step | Kind | Idle removed | Size |
|---|---|---|---|---|
| 1 | Take the dead route out: `.gatehouse.exs:246` names host `check`, which 217 cannot resolve and whose host refuses its key; the coordinator reports this project does not use 178, so delete the `ci:` seats (and the `handback:` host at `.gatehouse.exs:242`) so no gate tries it, parks on `missing_machine` or logs the failure. If the owner wants 178 (standing permission 18 allows it), wire it instead: key, alias, seats file | HOTFIX (`.gatehouse.exs`) | the route attempt on all 197 gate runs and the `missing_machine` parks like `a0248ef1`'s (over 1 h of a held slot); the CPU stays on 217 until step 2 | minutes |
| 2 | Swap the CPU weights: `prepush.slice.j2:6` and `heavy.slice.j2:6` from 1000 to 50, the loop units' slice above them | HOTFIX (loop_host role) | coders stop queuing behind checks; with step 3, W6 | an hour |
| 3 | Turns never wait on check load: `Room.machine/1` (`room.ex:39`) admits a turn at any 1-minute load and holds only on swap growth; `Room.ci/1` (`room.ex:55`) never holds a turn | HOTFIX (`start-work-by-server-load-only` is a draft whose code shipped; its evidence is extended) | 16,739 s (W6) | an hour |
| 3b | The orphan reaper counts a running gate as alive: `watch.ex:2391` treats a loop whose gate unit or `mix gatehouse.run` child still runs as live, and stops only a loop with neither | HOTFIX (`watch.ex`) | `a0248ef1`'s 30.8 min of killed precommit, its 62 min of failed answer deliveries and its second load wait; every gate over 30 min today (finish prepush p90 11,107 s) is at risk | an hour |
| 4 | Lint the task record before the commit and fill the ledger lines | CHANGE, draft `lint-the-task-record-before-the-commit` (`coding-loop/FR-2029`) | 23,533 s of cheap-lint reds | a day |
| 5 | The per-task check leaves the slot; a red becomes a fix task; no start check | CHANGE, draft `check-each-task-commit-off-the-slot` (`coding-loop/FR-2026` to `FR-2028`) | W1 green 45,453 s, the rest of W1 after step 4 about 4,000 s, W5 17,057 s: about 66,500 s | days |
| 6 | The finish enqueues and frees the slot; the slot is refilled at the hand-back | CHANGE, `coding-loop/FR-2030` and `FR-2019` in the peer draft `keep-development-independent-of-checks` | W7 42,049 s plus W9 | days |
| 7 | Dependents stack on a handed-back, unchecked branch and move forward with it | CHANGE, `coding-loop/FR-2020` and `FR-2021` in the peer draft `keep-development-independent-of-checks` | W11 and W12: 218 waiting changes become startable; dc460ede alone lost 4 tasks | days |
| 8 | Checks below coders by rule on every loop host | CHANGE, draft `run-checks-below-coders-on-the-loop-host` | keeps step 2 from regressing | hours |
| 9 | Batched, bisecting train with fix-forward on red; every landing hold, the `red_base` one included, expires | CHANGE, the peer draft `keep-checks-from-holding-anyone` (`coding-loop/FR-2023` to `FR-2025`), the draft `fold-a-long-landing-queue-into-one-merge-wave` and the approved `keep-one-train-in-flight` and `prove-landings-in-measured-batches` | 0 landed in 24 h today; main 1,607 commits ahead of `green` | weeks |

Steps 1 to 3b remove the waits a coder sees on load and the parks a dead route or a long gate causes, at once. Steps 4 to 6 remove about 132,000 s a day of slot time held by checks, all of the 36.7 h. With them a slot holds a task for its coder turn plus seconds of lint.

Approved changes the new drafts contradict, named here because their proposals and specs are not edited: `keep-coding-while-the-train-proves` (opt-in enqueue, synchronous per-task check), `park-a-loop-while-its-gate-runs` (slot back only for long gates), `admit-every-gate-run-through-one-seat` (its specs/gates/spec.md:45, "wait in the one ticket queue"), `spend-the-prepush-on-what-changed` (prepush waits on load). Each needs an SCR once the drafts are approved.

Also outside the check path: the worktree start failures (73 a day, section 3) and the misclassified harness parks (fixed in `407f42e6ed`).

## 7. Drafts: merged into the peer's or kept

The RESHER orchestrator's drafts (`keep-development-independent-of-checks`, `coding-loop/FR-2019` to `FR-2022`;
`keep-checks-from-holding-anyone`, `coding-loop/FR-2023` to `FR-2025` and `testing/FR-1834`) are on this branch from
`ebd32c6363`. This review's drafts were set against them; no parallel change is left.

| Draft of this review | Decision | Where it lives now |
|---|---|---|
| `start-a-dependent-on-the-unverified-tip` (was `coding-loop/FR-1998`, `verification/FR-1293` S6) | Merged, deleted | `coding-loop/FR-2020` (stack on any handed-back branch) and `FR-2021` (forward it) say the same and more. Its Lagrange figures (W11, W12) and the branch-pick rule are added to that change's design.md Evidence |
| `hand-a-finished-change-to-the-train-and-free-its-slot` (was `coding-loop/FR-1999`) | Merged, deleted | New `coding-loop/FR-2030` in `keep-development-independent-of-checks`: spec, contract, task 5.1, design D5, metric. It completes `FR-2019`: the hand-back moves to the last task's commit, and the finish gate and rehearsal move into the lander, red finishes going through `FR-2024` |
| `check-each-task-commit-off-the-slot` (`coding-loop/FR-2026` to `FR-2028`, `FR-003` modified) | Kept | Per-task check inside a running change; the peer drafts cover hand-backs and the train, not a check between two tasks of one change. Its fix-forward is the per-task form of `FR-2024` |
| `lint-the-task-record-before-the-commit` (`coding-loop/FR-2029`) | Kept | Before the commit in the slot; `FR-2025` formats on the train after the hand-back. Both are needed: 23 of 33 Lagrange per-task reds were cheap lint (section 3) |
| `run-checks-below-coders-on-the-loop-host` (`loop-host/FR-1551`) | Kept | Host CPU weights; no peer counterpart (RESHER's guard is load and disk on 130, `start-work-by-server-load-only` Evidence) |

Ids: the peer's are kept as written. This review's were 1994 to 1999 and are renumbered to `coding-loop/FR-2026` to
`FR-2030`, above the peer's 2025; `mix gatehouse.openspec.id_next coding-loop --peek` printed `FR-2026` on this
branch. Not claimed: a claim writes `refs/ids/<id>` on the shared remote, which this review may not push. Claim them
with `mix gatehouse.openspec.id_next --claim coding-loop/FR-2026 ... coding-loop/FR-2030` before approval.

## 8. The peer review's findings that hold for the Lagrange loop

Peer review: `3bb018af99:docs/agents/reviews/review-async-1204.md`, RESHER conveyor on 130, 2026-12-02/04.

| Peer finding | On 130 | On the Lagrange loop on 217 | Covered by |
|---|---|---|---|
| F1 slot idle from guards | CPU 249, disk 562, quota 425 slot-min in 48 h | The load hold is the CPU guard: 2,843 s of `dc460ede`'s 6,939 s idle; the hold is placed loop-wide (`load_admission.ex:33`) and asked for every coding turn (`accounts.ex:256`), so a check's load stops every coder (W6) | Plan steps 2, 3, 8; `start-work-by-server-load-only` Evidence |
| F2 sessions killed by their launcher's unit | `KillMode=control-group`, 106 of 122 starts dead in seconds | Same class, other cause: the watch's reaper (`watch.ex:2391`) stops a loop silent for 1,800 s while a gate runs; `a0248ef1`'s precommit killed by SIGTERM at 13:12:18 (W14) | Plan step 3b (hotfix); `coding-loop/FR-2022` keeps such a death from spending a restart |
| F3 generation cap spent by deaths | 117 changes at `MAXGEN`, 2102 open tasks | No generation cap, but the same loss: 73 of about 134 loops failed before a worktree (median 45 s), and `a0248ef1` spent 62 min in 17 answer-delivery failures | `coding-loop/FR-2022`; the worktree failures are outside the check path (section 6) |
| F4.1 hold with no expiry (`batch.hold`, main red) | 886 min of hold in 48 h | `red_base` at `104cd987` since 2026-11-29 and no landing in 24 h; the load hold lifts only when load drops; a parked loop keeps its slot (W13: 1,219 + 815 + 443 ticks "held by parked loops") | `coding-loop/FR-2023`; Evidence added to `keep-checks-from-holding-anyone` design.md |
| F4.3/F4.4 dependents wait for a landing; relaunch waits for main to move | 112 of 291 empty hand-backs name an unlanded dependency | `DependencyMet` reads ticks on main (W12): 218 of 728 approved changes wait; inside a change, tasks wait on an earlier task's commit reaching HEAD (W11, 55 events in 7 days) | `coding-loop/FR-2020`, `FR-2021`; W11 by `FR-2026` (a task ends at its commit) |
| F4.6 re-bisecting the same failure | `KeepAdministratorTest` in 19 red logs | Not measured on 217: 0 landings in 24 h, so no batches to bisect | `coding-loop/FR-2024` |
| F5 harness reds read as real; format reds sink batches | 51 of 115 logs with test-DB errors; 4 format reds | Per task, not per batch: 2 harness reds on `dc460ede` (rows 4 and 5), 33 per-task reds of which 23 cheap lint; `harness:network` asks left open after a later green (`dc460ede` 10:54, `1a95cf0b` 10:04) | `coding-loop/FR-2027` S3 and its ask-closing rule; `FR-2029`; `FR-2025` on the train |
| F6 work lost on a mid-work death | lanes push only at the end | Does not hold as loss: slots are worktrees of one repository on 217, so a reaped loop's task commits stay on its branch. But the branch reaches `origin` only through the lander (`packages/lagrange_loop/lib/lagrange/loop/land.ex:255`), so `FR-2020`'s "pushed branch" needs the push of each task commit | `coding-loop/FR-2026` (push each task commit before the next task) |
| P11 strict gates with a baseline | credo reds on old findings | `red_base` since 11-29 is the same shape: the base's own reds hold every landing | `testing/FR-1834` |
