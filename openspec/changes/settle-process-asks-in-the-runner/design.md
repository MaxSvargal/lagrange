# Design

## Context

The watch's tick already withdraws the asks of tasks the picker skips
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:136`), retries
machine parks whose base moved (`coding-loop/FR-795`) and lifts the holds
of structured blocked notes (`coding-loop/FR-779`). The decision store
gives one winner per ask and the watch delivers recorded answers
(`packages/lagrange_loop/lib/lagrange/loop/decide.ex:62`). The steward's
host actions show how a non-person answers and closes an ask through it
(`packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex:90`).
What is missing is a reader of the asks parked before these existed, and
of the classes nobody reads, that runs in every repository with no host
policy row.

## Evidence

Measured 2026-11-29 11:15 MSK on the loop host, read only, as dev1:
`mix lagrange.loop inbox` in `~dev1/loops/lagrange` and `~dev1/loops/resher`,
and the store `lagrange_loop_dev1` inside `BEGIN READ ONLY` (tables
`task_runs`, `loops`, `items`), each run's task read from its repository's
`main` (Lagrange 9682e6a88, RESHER ffa2dc405).

- Waiting runs: Lagrange 188 (oldest 2026-11-13 17:15 UTC), RESHER 120
  (oldest 2026-11-13 13:16 UTC). Open items addressed to the
  orchestrator, without the `raised` folds: Lagrange 691 (462 `wait`, 63
  `notice`, 35 `in_progress`, 12 `question`, 4 `same_ask`, 113 `ask`
  hold items, 1 `staging`, 1 `digest`), RESHER 214 (84 `wait`, 15
  `notice`, 101 `ask` hold items, 3 `approval`, 2 `question`, 5
  `same_ask`, 2 `spend`, 1 `staging`, 1 `digest`).
- Of the 188 and 120 runs, 3 and 4 have a `kind` (`agent`); every other run was
  parked before `coding-loop/FR-792` and has none, so the machine-park
  retry never reads it.
- The rules of this change, replayed over the 298 waiting runs addressed
  to the orchestrator (change requests left out), by class and action,
  Lagrange then RESHER: stale close 17 and 44; waits_on_task hold 41 and
  18; waits_on_change hold 8 and 1; waits_on_task answer 4 and 3;
  harness retry 9 and 17; base_conflict answer 20 and 1 (RESHER under
  the standing edit of D6); hook_findings answer 10 and 6;
  hook_nothing_staged 1 and 0; not_a_blocker 1 and 0; over_budget 0
  and 1; unclassified answer 40 and 19; needs_person escalate 20 and 3;
  spec_gap escalate 1 and 0; left 12 and 1 (owner stops, same-ask holds,
  a person-only red).
- So 285 of 298 runs leave the orchestrator's inbox on the first tick:
  61 withdrawn, 26 retried, 68 held until what they wait on lands, 106
  answered for the coder, 24 escalated to the person.
- RESHER's 44 stale runs: 22 coder blocks, 7 base conflicts, 8 harness
  faults, 6 refused commits and 1 other, each of a task RESHER's `main`
  already ticks.

## Decisions

- **D1. The runner records the answer; the watch delivers it.** Each
  action goes through `Decide.decide/4` with `by: :orchestrator`,
  `person: "runner"`, `surface: "runner"`. A close and a retry take an
  effect that withdraws the run (`Inbox.withdraw_run/3`), a hold one that
  places the hold. The one-winner rule and `already applied` hold as for
  any answer, and an answer waits for the next delivery like the
  orchestrator's own. Alternative: answer through `Runner.answer/4` in
  the tick. Rejected: a coder turn inside the tick blocks it.
- **D2. Fifteen minutes before the runner reads an ask.** A run parked
  this minute may be answered by a turn already running, and the base may
  be landing its task. Fixtures of other suites park asks and tick at
  once; they stay untouched. The watch passes `settle_now:` for tests.
- **D3. Once, then escalate.** A class whose answer may not settle the
  ask (a hook finding, an unclassified block, a harness fault, a derived
  file conflict) is answered or retried once per task, counted by its
  `settled` events, and then escalated or alerted. The answers never
  loop.
- **D4. A hold reuses `coding-loop/FR-779`.** The new `:settle_hold`
  action of `Lagrange.Loop.Store.TaskRun` clears the ask of a waiting
  run; a `verdict` event `held` with the hold makes `Blocked.held/1` and
  `Blocked.lift/2` treat it as a structured note's hold. No migration.
- **D5. Machine parks stay with `coding-loop/FR-795`.** A run whose kind
  is `harness`, `base_moved`, `stale_approval` or `wall_time` is left to
  `Lagrange.Loop.MachineParks`, which retries it on a moved base.
- **D6. RESHER's standing setting.** RESHER's `loop:` has no
  `standing:`, so its overflows and base conflicts ask. The
  orchestrator's person commit adds the line Lagrange carries
  (`./.gatehouse.exs:183`):

  ```elixir
  standing: [overflow: :split, base_moved: :merge, reserve: [:critical], split_depth: 2],
  ```

  after `repairs: 2,` in RESHER's `.gatehouse.exs`. A critical change
  still asks.

## Not done

- The `wait` items of the watch (546) stay addressed to the
  orchestrator: `Lagrange.Loop.Health` and `Lagrange.Loop.Limits` read
  them. Readdressing them is a follow-up.
- Of the 78 open notices, 75 name an `until` or `resume at` time that
  passed before 2026-11-29 08:15 UTC (account sign-in moves and rate
  limits); `close_stale/3` closes them. The account code opens one per
  change; folding them is a follow-up.
- `coding-loop/FR-737`'s close reasons and its `decide` path, and the
  named tests of `coding-loop/FR-504` and `coding-loop/FR-738`, stay with
  their changes' tasks.

## Open questions

- Should the 15-minute age be a setting? Recommendation: no, until a
  repository needs another value.
