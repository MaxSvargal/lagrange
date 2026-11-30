## Context

The census of lane lgstable-1129 (the file ~/orch/lgstable-1129.md on the loops host 130) measured 7 days of the Lagrange and RESHER loops, the train queue and the lanes. Its section 2 lists 22 states with no time bound, no owner or no alert on exit. Its section 3 lists 9 hold kinds with no common deadline field and 95 out-of-platform scripts, of which 76 can be deleted and 16 merged. This design turns census sections 4 to 6 into one checker, one hold record, a drill verb and the weekly vitals.

## Goals / Non-Goals

Goals: every incident of the census is detected within 15 minutes, by the platform, and healed or escalated to a person within a bound. Fewer mechanisms than today. The loops do all work, and lanes are deleted on a measured condition.

Non-Goals: the resume, the queue, the delivery and the capacity routing themselves (other drafts, see the proposal); drills against the live loops.

## Decisions

### D1. The checker runs outside the BEAM it watches

The loop's own alarms (`Lagrange.Loop.Crashes`, `Lagrange.Loop.IdleRedAlarm`) need the loop app to boot. On 2026-11-29 the RESHER loop did not boot 49 times in a row (census R9), so neither fired. The checker therefore has two halves:

- The root collector `lagrange-health-units`, a shell script, already runs on its timer. It adds `NRestarts`, `ActiveEnterTimestamp` and the newest journal timestamp of each `lagrange-*` unit to its files, and writes a heartbeat.
- The health pass runs in the steward's own checkout, built apart from the product checkouts. It reads those files and evaluates the invariants.

On 178 a check reads the heartbeat over the existing ssh entry. A heartbeat older than 10 minutes is a person alert, so the checker is watched by a second host.

### D2. The invariant set

These are census section 4, I1 to I11. Each row is one `Lagrange.Loop.Invariants` check with its bound, alert and heal.

| id | invariant | bound | heal |
|---|---|---|---|
| I1 | main green on the full suite after a landing | 60 min | prove on a reserved seat; on red, stop landings on the repository and open a fix item; revert the landing set after 2 h |
| I2 | each active unit has a live, progressing process | NRestarts +3 in 15 min, or no progress line for 30 min | stop; rebuild the app when the error names a missing module; start; at most twice |
| I3 | no resource held without progress | lease of 30 min | release; park the run as `harness` |
| I4 | every hold has an owner and a deadline | 24 h person, 2 h machine | lift a machine hold whose check passes; re-ask the owner |
| I5 | no runnable work while seats or slots are free | 15 min | start; route to 178 first |
| I6 | no build or test on the agents host; load under 2 x cores | 30 min | route to 178; shed the lowest priority |
| I7 | deployed pins equal main | 2 h | platform pin and converge |
| I8 | asks answered or escalated; none outlives its run | 4 h; 1 h after the run ends | settle mechanical asks; close orphans with a notice |
| I9 | stopped sessions resumed or moved | reset + 10 min | resume, or continue on any account with room |
| I10 | disk free above floor plus margin | 15 %, alert at 12 % | sweep in a fixed order; never a live session's tree |
| I11 | the checker and the alert channel are alive | 10 min | none; a person alert |

A heal runs at most twice per incident; the third time the alert goes to the person channel. Every heal writes a start and a result event, as steward actions do.

### D3. The person channel

An alert item that the orchestrator inbox has not read for 30 minutes is also written to the person channel. The channel is a command the host profile names (`alert_command`); when none is named, it is a file under the health directory that the console shows. The inbox stays the first route, so nothing changes while an orchestrator session reads it.

### D4. One hold record

`Lagrange.Loop.Store.Hold` gains `until` (a time) and `check` (the name of a lift check). Every kind uses it: person pause, staging, breaker, spend, stream, limit and load holds, and the train holds of the queue (`land-every-branch-through-a-platform-train-queue`).

- A machine hold whose check passes is lifted by the checker.
- A hold past `until` is the alert `hold:overdue` to its `by`.
- `stream:` holds from `park_ceiling` are no longer placed. The ratio opens one fix item per stream instead (census section 3a: 3985 change-hours held, no harm prevented).

### D5. Fault drills

`mix lagrange.loop drill FAULT --copy DIR` runs one fault of census section 5 against a copy of the loop. The copy has its own Unix user, its own database restored from the newest dump, its own mirror clone and one reserved 178 seat. The verb refuses to run unless the copy's profile names the copy's own user and its database differs from both live loops' databases. It records the time the fault was injected, when it was detected and when it was healed, and compares them with the bound.

The drills are F1 to F15:

| drill | fault | detect / heal bound |
|---|---|---|
| F1 | kill an agent session | 5 / 15 min |
| F2 | usage stop | reset + 10 min |
| F3 | session refused ("Not logged in") | 10 min |
| F4 | disk at the floor | 2 / 15 min |
| F5 | `_build` deleted | 5 / 20 min |
| F6 | deps changed under a running loop | 20 min |
| F7 | ssh to 178 dropped | 5 min, no false red |
| F8 | red main | 60 min, landings stopped at once |
| F9 | stuck lock | 30 min |
| F10 | crash loop of the loop unit | 5 min |
| F11 | self-locking hold | 2 h |
| F12 | the checker stopped | 10 min |
| F13 | stale pin | 2 h |
| F14 | ask on an ended run | 1 h |
| F15 | idle capacity | 15 min |

The drills run weekly from a timer, and after every change to `Invariants`. A drill past its bound is a red verdict.

### D6. Vitals and the lane-retirement condition

`mix lagrange.loop vitals --week` prints the census section 7 metrics: the 178 idle share, the 130 overload share, the loop idle share, MTTD, MTTR, the share healed without a person, tasks closed per day and hand acts. It also prints the lane-retirement condition, which census section 6 states. The condition holds when all of the following were true for 7 days in a row:

- no bridge script ran;
- no landing skipped the queue;
- at least 90 % of incidents were healed without a person;
- MTTD was at most 15 minutes and MTTR at most 60 minutes on the drills;
- every drill was green;
- the loops closed at least the baseline tasks per day;
- no lane was launched for work a loop could hold.

The vitals print each clause with its measured value. Deleting the lanes stays a person's act.

## Risks / Trade-offs

- A heal that restarts a unit can kill a push half done (census section 2, D7). The heal therefore waits for the unit's current git child to exit, for up to the 90 s stop timeout, before it stops the unit.
- A machine-hold lift check that passes falsely re-opens a stream that should stay held. The fix item that replaces the park_ceiling hold keeps the signal, and the drill F11 proves the lift.
- The person channel can be noisy. One message per incident and one digest per hour bound it.

## Evidence

All figures come from the census file ~/orch/lgstable-1129.md. Each one cites its own source lines there: J = the loop unit journal, E = trainq events.log, D = decisions.tsv.

1. R9, the RESHER crash loop: 49 failures and 48 restarts, 2026-11-29T11:19Z to 12:22Z (J:822093-837245). No alert fired, and NRestarts read 48 afterwards. `packages/lagrange_loop/lib/lagrange/loop/service_unit.ex:95` sets `Restart=on-failure`, and `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:30` lists only failed units.
2. R5: run unit 44e51be2 held the RESHER migration lock 9.5 h after its run reported `blocked` (J:763462-838443). It was released within a minute of the hand resume (D:3761).
3. R6: six Lagrange streams were held by park_ceiling at once, 196 changes, for up to 27.1 h, and all were lifted by hand (J:838923-838925, D:3760). `packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:107` judges the ratio over the last tasks of a stream that starts none.
4. R2: 16 lanes stood 168 min on a usage limit, and a hand bridge resumed them (D:3748, D:3758).
5. R10: Lagrange main was not green for 9.8 h in 19 streaks, 205 min of them on 11-29, with 6 proves UNPROVEN (E:3283-3437).
6. R3: 178 ran no gate for 12.6 h while work was queued (trainq events, census section 3 of the trainq paper).
7. R11: 178 ran a Lagrange pin 823 commits behind main for 5 days (D:2497, D:3401).
8. R7: 65 runs wait on an ask, with a median open age of 129 to 143 h; 31 of 60 ask items sit on loops that have ended.
9. `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:46`: a hold's `lifts` defaults to `"resume"` and has no time.
10. `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:11`: findings go to the orchestrator through `on_wait` only.
