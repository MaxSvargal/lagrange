## Context

A loop turn is one agent CLI session, or one runner step that starts none. `turn/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3370-3456`) builds the request every coder-like kind sends. The prompt is the only part that varies, set by whichever function called `attempt/4`. The model is the session's, or the fallback entry when `a.role == :fallback`. The tools are always `RolePrompt.tools(:coder, ...)` and the schema always `Prompt.note_schema/0`. The planner (`planner_turn/4`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:4854`) and the reviewer (`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:107-173`) build their own requests and repeat the walls. Two approved structure changes, `split-the-runner-by-responsibility` and `finish-the-runner-split-and-hold-its-state-in-one-struct`, move these functions into `Runner.Turn`, `Runner.Outcome` and the other split modules, and change no behaviour. This change runs after them, on the moved code.

## Goals / Non-Goals

Goals: a new kind is one module plus one registry line. The runner holds the walls, the slot and the event log, and nothing kind-specific. Escalation is data. Every request sent today is sent unchanged.

Non-goals: see proposal.md.

## Decisions

- **D1. A behaviour, not a DSL.** Six callbacks cover what differs between kinds (entry, tools, prompt, schema, check, next). Plain modules are greppable and testable one by one, and the compiler checks callbacks. A Spark DSL would add a dependency to a library-layer package for no gain at thirteen to twenty kinds.
- **D2. The engine stays out.** `lagrange_engine` has stages and flows, but it sits in the `framework` layer above `lagrange_loop` (`ops/layers.exs:199-237`). Its runs are Oban jobs, billed in USD per tenant. The loop needs one process per change and an event file. Borrowing the idea and not the package keeps the layer rule.
- **D3. One `Turn.run/4` holds the walls.** The spend, idle-round and soft walls, the account slot (`account_turn/4`) and the launch window move out of `turn/4` into `Turn.run/4`. The planner and the reviewer gain them through the same path. Before this change the reviewer had only the context wall. That is a behaviour change for the reviewer: its session can now halt on the spend wall. The planner keeps `cap: nil` for idle rounds, declared as `idle_rounds: false` on its kind.
- **D4. `next/2` returns data, and the runner interprets it.** The outcomes stay what `Runner.Outcome` classifies today (pass, findings, blocked, overflow, stop). `next/2` maps each outcome to a step. The runner has one interpreter for steps and none for kinds. This is what lets `triage` say "park with reason" and `verify` say "back to own tier" without new runner code.
- **D5. Same requests, proven by recording.** Task 1.1 records the request each of the thirteen kinds sends for one fixture task before any code moves. `coding-loop/FR-2180/S1` compares against those recordings. A refactor that silently changes a prompt or a tool list fails there.
- **D6. The structural test reads source.** It scans `runner.ex` and `runner/*.ex` for atoms and strings that equal a registered kind name, inside `case`, `if`, `cond`, function heads and `==`. A generic guard is out of reach without a gate step, and the gate freeze forbids new steps. So this is an ordinary test in `lagrange_loop`'s suite.
- **D7. The ladder counts checks, not models.** `route-each-task-by-its-tier` already says "climb one tier after two failures". This change makes that a table and puts restart on it as the top rung. Two tiers may name one model (S2), so comparing models is wrong. The count is read from the event log, as in `FR-2157`.
- **D8. `gate` migrates; the other new kinds wait.** `route-each-task-by-its-tier` has `depends_on: []` and moves most coder turns off opus. Making it wait on two structure changes and this one would cost real money each week. Its gate path is one function, and task 3.2 migrates it. `triage`, `verify`, `brief`, `mutation_repair` and the light review are not started, and gain this change in `depends_on`.

## Risks / Trade-offs

- [The migration changes a prompt or a tool list by accident] -> D5's recordings fail the suite on any byte of difference.
- [Two lanes edit `runner.ex` at once] -> `depends_on` orders this change after both split changes, and the new-kind changes wait on it.
- [Waiting delays `triage`, `verify` and `brief`] -> they save tokens per task and nothing breaks without them, while tier routing lands at once. If this change has not landed two weeks after the split changes do, the orchestrator drops the edge for `check-a-task-is-ready-before-its-turn` and records why.
- [The reviewer now halts on the spend wall] -> a review session today averages under one tenth of the wall (81 review turns in the week to 2026-12-08). A halted review is an `unknown` verdict, which is asked once more (`coding-loop/FR-027`).
- [A product kind under `turn_kinds:` misbehaves] -> it runs under the same walls and slot, and the loop start refuses a module that does not implement the behaviour.

## Forward review

### Related changes

- `split-the-runner-by-responsibility`, `finish-the-runner-split-and-hold-its-state-in-one-struct`: depended on. This change edits the modules they create.
- `route-each-task-by-its-tier`: depended on. Its `gate` turn and its tier escalation are migrated (D7, D8).
- `check-a-task-is-ready-before-its-turn`, `brief-thin-tasks-for-sonnet`, `prove-cheap-tier-tests-catch-faults`: gain this change in `depends_on`, so their kinds land as declarations.
- `check-every-verdict-by-its-subjects`: depends on this change. It supplies the `check/2` that the review, triage and brief kinds share.
- `keep-one-model-table`: independent.
- `keep-the-flow-runner-to-its-step-walk`: unrelated. It is the engine's flow runner, not the loop's.

### Options

Two-way door: the behaviour is internal to `lagrange_loop` (`@moduledoc tier: :internal`), and `turn_kinds:` and `ladder:` are new settings no product sets yet. Reverting moves the bodies back into the runner.

### Load and time budget

Dispatch adds one registry lookup per turn: microseconds against turns of minutes. The ladder reads the event log, which `FR-2157` already reads for its count.

### Complexity

O(kinds) at loop start for the registry check. O(1) per turn.

### Resource bounds

No new processes, files or connections. The registry is a compile-time list plus the configured modules.

### Recursion and re-entry

`next/2` may name another kind. The chain is bounded by the walls of each turn and by the ladder's top rung. The loop start refuses a `next/2` that names an unknown kind. A cycle between kinds still meets the `repairs:` limit and the change breaker.

### Failure and degraded mode

A kind whose `check/2` raises: the turn records `kind_failed` with the kind and the error, and the task parks `blocked` for the orchestrator, as an unknown outcome does today. Other changes go on.

### Security and tenancy

Tools are declared per kind and passed as the session's allowed list. A read-only kind (review, triage) cannot be given edit tools by a prompt. n/a for tenants: the loop is an operator tool.

### Public interface

New: the `Lagrange.Loop.Turn` behaviour, `loop: [turn_kinds:]`, `loop: [ladder:]`, the `kind` field on `turn` events. Unchanged: every event name and field, and `mix lagrange.loop` options.

### Observability

`metrics --tokens` groups by the new `kind` field. Metric `runner_branches_per_turn_kind`:
- Baseline: 13 kinds hand-coded in `runner.ex` (Why); the file is 6375 lines on 2026-12-09.
- Target: the structural test of `FR-2180` passes with 0 findings, and each of the five later kinds lands with 0 added lines in `runner.ex` and `runner/*.ex` (`git diff --stat` of its landing).
- Guard: first-pass share and turns per closed task within 5% of the week before landing (`metrics --tokens --days 7` on 217).

### Second and third step

Next: `check-every-verdict-by-its-subjects` gives `check/2` one shape. Then the five new kinds land as modules. At 10x kinds, the registry may become a generated table for `metrics`, with no change to dispatch.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3370-3468`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3820-3890`,
`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:107-173`,
`ops/layers.exs:199-237`.
