## Why

Every ask stops a coder session. The answer resumes it, and the resumed coder loads its context again (cache reads, files read again) before it does anything, so a round trip costs tokens and wall time even when the answer is mechanical. Three kinds of ask in both loops have only one answer, and the runner can give it before it writes the ask:

- **The base moved and the merge conflicts in files a tool merges.** The runner tries `coding-loop/FR-364`'s rule merge first (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1206`). Its lock rule takes the base's `mix.lock` only when no commit of the branch changed it (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/base_rule.ex:90`). A branch that added a dependency therefore asks. A `tasks.md` or `measurements.md` with no merge driver in the product's `.gitattributes` asks too. A conflict the rule merges still parks the run and answers it at once (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:1264`), so it writes an ask row and a closed row.
- **The task commit finds nothing staged.** `Gatehouse.OpenSpec.TaskCommit` refuses with "nothing is staged" when the worktree equals HEAD. The runner parks on that refusal as on any hook refusal (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2914`). In the one sample read, the task was already ticked and committed on the branch, and the coder changed nothing.
- **A harness red.** A gate that names no step, a slot with no dependencies, a worktree that is not ready or a build race parks at once (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/runner.ex:2619`). The ask carries the log path and the output's tail, so no two asks share a shape: each run is its own cause (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/causes.ex:103`) and its own inbox item (`lagrange@4c48c58f6:packages/lagrange_loop/lib/lagrange/loop/inbox.ex:267`). The steward's retry (`coding-loop/FR-793`) acts only after the park.

## Evidence

See design.md, "Evidence".

## What Changes

- **`coding-loop/FR-1933`: the base rule takes the base's lock and keeps both sides of task and measurement files.** A conflicted lock file (`mix.lock`, `package-lock.json`) takes the base's version whoever changed it. The refetch (`deps.get`) then runs, and what it writes to the lock goes into the merge commit. A conflicted `tasks.md` or `measurements.md` with no merge driver keeps both sides' lines. A conflict in any other file leaves the ask as before. A rule merge writes no ask row: the run starts answered, and the `rule_answer` row is the notice.
- **`coding-loop/FR-1934`: a task commit that finds nothing staged on a HEAD that already ticks the task closes the task on HEAD.** The runner records a `rule_answered` event and a `rule_answer` row with rule `committed`. It writes no ask.
- **`coding-loop/FR-1935`: a harness red is checked again twice before the turn is judged, and past that it is one ask per cause.** A check that ends with environment `harness`, `slot`, `not_ready` or `build_race` runs again up to 2 times. The route picks the seat, and a worktree that is not ready is refetched first. Each retry writes a `harness_retry` event and a `rule_answer` row, and no ask. The third red parks as before. Its ask ends `; retried 2 times; cause: NAME; answer every run of it with mix lagrange.loop answer --cause ID`. NAME is one of `deps_lock`, `missing_module`, `db_42P07`, `timeout`, `seat` or the environment kind. `Lagrange.Loop.Causes` and the inbox fold read every ask of one NAME as one cause and one item.

## Non-Goals

- The steward's ask rules and policy (`coding-loop/FR-1653`, `coding-loop/FR-1654`): lane lgasks-1129 owns them. This change acts before an ask exists, and it leaves the steward's rules on parks as they are.
- Coder token and prompt cuts: lane lgagentcost-1129.
- The current backlog of asks: lane lganswer-1129.
- A hook refusal whose cause is the branch being behind its base: approved `answer-hook-refused-commits-by-rule-and-asks-by-loop-id` (`coding-loop/FR-1627`).
- Steward retries of machine parks: approved `retry-a-run-parked-on-a-machine-fault` (`coding-loop/FR-793` to `FR-795`). Fewer parks reach it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1933`, `coding-loop/FR-1934` and `coding-loop/FR-1935`. A harness red now waits for its retries before the park that `coding-loop/FR-525` names, and a rule merge no longer parks before `coding-loop/FR-364` answers it.

## Metric

- `mechanical_asks_per_day`: ask rows a day of the three kinds, read from the verdict stream (`/var/lib/lagrange/verdicts/stream.jsonl`). The base is in design.md. The target is 0 rule-mergeable base asks and 0 nothing-staged asks a day, with harness asks down to one per cause a day.

## Impact

- Package `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `packages/lagrange_loop/lib/lagrange/loop/base_rule.ex`, `packages/lagrange_loop/lib/lagrange/loop/ask_stream.ex`, `packages/lagrange_loop/lib/lagrange/loop/causes.ex` and `packages/lagrange_loop/lib/lagrange/loop/inbox.ex`. The tests are in `packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs`.

## Consumers

- The Lagrange loop on 130 (`/home/dev1/loops/lagrange`): its runner writes the asks in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`.
- The RESHER loop on 130 (`/home/dev1/loops/resher`) runs the same runner through its Lagrange pin. Its standing `base_moved: :ask` keeps every base conflict an ask today.
- The orchestrator: `mix lagrange.loop inbox` shows one item per harness cause, which `answer --cause` answers.

Cost: about 3 tasks in `lagrange_loop`, and up to 2 extra gate runs for each harness red.
Escape hatch: revert the change's commit. Every conflict, empty commit and harness red then parks with an ask as before.

Port: this change was written and implemented on the RESHER line of Lagrange (commits e1d9b80e7d, hotfix branch `hotfix/hf-approve-agenttools-1129`), which diverged from this main. Here it lands as its own change: cherry-pick those commits where they apply and resolve the rest against this main's code. Where a task names a gate on host 178, run the gates this repository's loop runs instead. Operator 2026-11-29 (translated): "Yes, apply the recommendations."
