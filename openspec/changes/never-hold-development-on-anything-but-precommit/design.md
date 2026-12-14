## Context

The owner rule (proposal, "Why") leaves two gates that may refuse: a lane's precommit and the gate of the merged tree at landing. Everything else becomes asynchronous: an inbox fix item, a fix-forward change or a routing to the culprit's owner. The inventory below lists every condition in `packages/lagrange_loop`, `packages/gatehouse` and `packages/gatehouse_openspec` that refused or delayed a run start, a lane start, a hand-back or a landing at base `74394da308`. Paths: `LL` is `packages/lagrange_loop/lib/lagrange/loop/`, `GH` is `packages/gatehouse/lib/gatehouse/`, `GO` is `packages/gatehouse_openspec/lib/gatehouse/open_spec/`.

## Inventory

| file:line (base) | Waits on | Gates | Verdict | What it becomes |
|---|---|---|---|---|
| LL/invariants.ex:476 `main_finding/4` | a red prove of main places hold `landing:REPO` | every landing | async | done: the fix item for the owner only (`coding-loop/FR-1959`) |
| LL/land.ex:63 `held/2` | an active `landing:REPO` hold | every landing | async | done: removed |
| LL/land.ex:126 `queued/5` | `held/2` before it queues | runner landing | async | done: queues at once (`coding-loop/FR-10026/S1`) |
| LL/runner.ex:1457 | `{:error, :hold}` parks `landing:CHANGE` | run finish | async | done: the branch is gone, nothing returns it |
| LL/plan_run.ex:197 | `Land.held/1` before a plan lands | plan landing | async | done: removed |
| LL/train.ex:372 `lander/3` | `Land.held/1`: no lander starts | queue lander | async | done: removed (`coding-loop/FR-10026/S2`) |
| LL/steward/host_actions.ex:27 | `Land.held/2` refuses the steward's land | steward landing | async | done: removed |
| (none) active `landing:` holds on 178 | placed before this change | every landing | async | done: lifted by `platform` each tick (`coding-loop/FR-10027`) |
| GO/land/train.ex:30, GO/land/split.ex:34 | a base red reruns once, then holds the whole train (`hold_all`) | train landing | async | done: `base_red: :land` is the default (`coding-loop/FR-1968`); `drain/3` has no production caller yet |
| LL/verdict_react.ex:101 `act("env")` | a gate that lacked an input places hold `all` | every run start | async | later (task 2.1): an inbox fix item, no hold; rerun on the item's close |
| LL/config.ex:131, LL/runner.ex:1019 `finish_change` | `finish_gate: "prepush"` by default: a run's finish waits on the full proof | run finish and landing | async | later: task 3.3 of `replace-prepush-with-an-async-mix-check` (default `precommit`) |
| GO/land/steps.ex:29 `gate_steps/0` | the queue lander's finish gate is `gatehouse.handback` and `prepush` | queue landing | async | later (task 2.2): the merged tree's `precommit` |
| GH/handback.ex:212 | the hand-back's prepush on the merged tree; `pending-heavy` refuses | hand-back | async | later (task 2.3): precommit of the merged tree; heavy tiers and prepush go to the host's `mix check` |
| GO/land/train.ex:203 | a `migration: tests` change without a green report is held | train landing | async | later (task 2.4): land, open a fix item for the missing report |
| GH/warns.ex, GH/ceilings.ex, GO/freeze.ex | expired warns, a raised ceiling, a frozen capability fail a step | prepush, openspec check | async in prepush | nothing to do here: they refuse only through the prepush or check, which no longer refuses a landing once the rows above land; in precommit they are precommit |
| LL/staging.ex:166 | hold `staging` after a failed deploy | staging deploys only | async | unchanged: refuses no run, lane or landing |
| LL/health.ex:228, LL/main_repair.ex | a red main opens alerts and a repair session | nothing | async already | unchanged |
| GO/lane_push.ex:65 `green/2` | the lane's precommit verdict on HEAD | lane push | keep | precommit |
| LL/runner.ex:1442 `land_red` | the merged tree's gate at landing | landing | keep | the merged tree's gate |
| GO/lane_new.ex:57 | name, free directory, claim, a ready worktree | lane start | keep | mechanics, no verdict |
| LL/preflight.ex:43, LL/runner.ex:175 | tools, database, sign-in, a `deps.get` after a moved lock | run start | keep | environment: a run could not work without it; refuses nothing over the base's state |
| LL/watch.ex:720, LL/priority_hold.ex, LL/steward/pause.ex | holds `all`, `unprioritized`, `steward` placed by a person | starts | keep | a person's pause |
| LL/spend.ex, LL/stop.ex, LL/file_hold.ex, LL/stream_cost.ex | `change:` and `stream:` holds on spend, stop or a file hold | starts | keep | budget and a person's stop, no verdict |
| LL/runner.ex:1170, 1266 | archive readiness, the reviewer's blocking verdict | landing | keep | the change's own content, judged in its run |
| GO/land.ex:314 | an entry `held` on a named dependency | queue landing | keep | ordering, no verdict |

Excluded (other owners or capacity): account limit holds (`LL/limit_hold.ex`, `LL/accounts.ex`), heavy-run seats (`LL/runner.ex:1045`, `GO/land/steps.ex:43`), load admission (`LL/load_admission.ex`), the carried check and the gaming and readonly verdicts (lane `lgrefuse-1214`), the drill hold.

## Decisions

- **D1. Remove the hold, keep the fix item.** The hold's only reader was `Land.held/2`; with the reader gone a placed hold would be noise in `status` and the health pass. The `main:red` finding and its fix item stay, so the culprit's owner still gets the work.
- **D2. The `hotfix` option is left unread, not removed.** The steward's row and `Land.queued/5`'s options may still carry it; reading nothing is harmless, and removing it from callers outside this repository would break them for no gain.
- **D3. The self-lift is a bulk update on each watch tick, not a migration.** `HoldLift.retired/0` runs one `UPDATE ... WHERE lifted_at IS NULL AND target LIKE 'landing:%'`; on no matching row it costs one indexed query. A one-off migration would need a deploy order and a down step for no benefit.
- **D4. `base_red: :land` becomes the default.** A base red is main's own red, which the owner rule makes asynchronous; `:rerun` stays for a repository that asks for it.
- **D5. Rows marked later.** Each converts a further refusal and carries its own tests; they are tasks of this change so its finish names them, and the replace-prepush row is that approved change's task 3.3.
