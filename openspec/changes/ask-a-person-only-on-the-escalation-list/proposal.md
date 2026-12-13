## Why

The owner set the direction on 2026-12-13 and approved it for this draft: "agents must not and need not stop and ask questions (except critical or important product ones); they apply best practices themselves, and if needed write proposals at the end of the work, at the hand-back." The orchestrator already works that way (`coding-loop/FR-122`, `coding-loop/FR-123`, `coding-loop/FR-699`, `coding-loop/FR-702`); nothing holds a coder session to it. A coder may set `blocked` to `needs_person` or `missing_machine` for anything (`coding-loop/FR-777` to `coding-loop/FR-780`, `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`), and the runner parks it as an ask. See design.md, `## Evidence`.

MEASURED on RESHER over the 48 h to 2026-12-13 (items table, kind `ask` or `crashed`): about 98 stops.

- About 78 were environment faults dressed as asks: "the loop's process ended while N was open; the work so far is kept" 49 times (`coding-loop/FR-381`), "harness:slot-deps: deps/ is off mix.lock" 10 times (`coding-loop/FR-2241`), `missing_machine` about 9 times (slot deps lock mismatch, deps not writable, no gate seat for a test run), a platform crash or an orphan 6 times.
- About 10 were acts the person's standing grants already cover: accept or reject an SCR, a task marked as a person commit, apply a contract patch, approve deleting hand-written tests, "held for another developer".
- About 3 were real product questions.
- An ask to the person took 390 min on average to close; the delivery of an answer took a median of 65 min.

## What Changes

- **`coding-loop/FR-10017`: a coder's `blocked` is admitted only for a closed escalation list.** The kinds a coder may name are the two waits (`waits_on_task`, `waits_on_change`, holds with no ask, as `coding-loop/FR-779` has them) and seven escalations: `data_loss`, `money`, `security`, `tenant_isolation`, `irreversible`, `spec_contradiction`, `product_question`. `needs_person`, `missing_machine`, a string and any other kind are refused and the same session is resumed once with "decide with the best practice and record it"; the same refusal again is judged as a finished turn and gated. An environment fault a coder reports goes to the runner's own gate. An admitted escalation parks that one task; the loop's other tasks go on. Fail closed: a kind not on the list is never admitted.
- **`coding-loop/FR-10018`: an environment fault never becomes an ask.** A process death with kept work is resumed by the watch in the tick that reaps it. Slot deps off `mix.lock` after the refetch hold the run with no ask, and the next watch pass starts it again, refetching. A coder's busy seat is the runner's gate to wait on. After `Blocked.env_limit/0` (3) failures of one task the orchestrator gets an alert, never a question.
- **`coding-loop/FR-10019`: an act a standing grant covers is decided by the steward by rule and logged with the grant id.** The grant is the `grants:` table of the steward policy (`coding-loop/FR-904`), the one source of truth; this requirement adds the person-act kinds `scr_accept`, `scr_reject`, `person_commit`, `contract_patch`, `test_delete` and `held_for_other` to the kinds a grant `to: steward` may list, narrowing `coding-loop/FR-905` for exactly those kinds.
- **`coding-loop/FR-10020`: product questions are asked ahead, and a coder takes the reversible default meanwhile.** The planner collects a change's open questions (`coding-loop/FR-699`) into one batch before its first task. Until answered, the coder takes the reversible default, records it as a `provisional` decision and goes on; a different answer later files an SCR.
- **`coding-loop/FR-10021`: every coder hand-back carries Decisions and Proposals.** The closing note gains `decisions` (choice, source `spec`, `design` or `best_practice`, `provisional`) and `proposals` (risk, debt, spec gap); the steward turns each proposal into a draft change, or extends a matching open draft.
- **`coding-loop/FR-10022`: asks per 50 closed tasks is a metric with an alert.** `metrics` reports asks per 50 closed tasks (target under 1) and the share of asks that were environment faults; over the target the orchestrator gets an alert.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-10017` to `coding-loop/FR-10022`. They supersede, where they differ, the kinds of `coding-loop/FR-777`, `coding-loop/FR-778` and `coding-loop/FR-779`, the check order of `coding-loop/FR-780`, the person escalation past the limit of `coding-loop/FR-381`, the park of `coding-loop/FR-2241/S3`, and the not-granted person steps of `coding-loop/FR-905` for the six kinds named above.

## Non-Goals

- A switch or setting that brings the old kinds back: they are removed, not toggled.
- The orchestrator's own rules (`coding-loop/FR-122`, `coding-loop/FR-123`): unchanged.
- A machine park after the gate's retries (`coding-loop/FR-1943`, the steward rule `harness_fixed`): already one cause-grouped item for the orchestrator; turning it into a hold is task 2.3.
- Approving a change: stays the person's (`coding-loop/FR-905`).

## Metric

| Item | Baseline (MEASURED 2026-12-13, RESHER, 48 h) | Target |
|---|---|---|
| Asks per 50 closed tasks | about 98 stops in 48 h | under 1 |
| Share of asks that were environment faults | about 78 of 98 | 0 |
| Asks a standing grant covers | about 10 of 98 | 0 |

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`: the kinds, the escalation list, the refusal, `env_limit/0` and the `env:` hold.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the refusal's resume and gate, the slot-deps hold and its alert.
- `packages/lagrange_loop/lib/lagrange/loop/reap.ex`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the orphan answered in its reap tick, the alert past the limit.
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and the coder system prompt, `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`: the escalation list.
- Later tasks: `packages/lagrange_loop/lib/lagrange/loop/steward/` (grants, proposals), the planner's question batch, `metrics`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/escalation_list_test.exs` (new), `packages/lagrange_loop/test/lagrange/loop/blocked_kind_test.exs`, `packages/lagrange_loop/test/lagrange/loop/deferred_task_test.exs`, `packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs`, `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`.

The app touched is `lagrange_loop`; the modules are `Blocked`, `Runner`, `Reap` and `Watch`.

## Consumers

- Coder sessions of every product loop, through the system prompt and the closing note's schema.
  Cost: a `needs_person` or `missing_machine` note comes back once as "decide with the best practice and record it".
  Escape hatch: an escalation kind still parks the task for a person.
- The orchestrator, through the inbox.
  Cost: environment faults reach it as alerts after three failures instead of as asks at once.
  Escape hatch: `mix lagrange.loop answer` and `abandon` act on a held run as on a parked one.
