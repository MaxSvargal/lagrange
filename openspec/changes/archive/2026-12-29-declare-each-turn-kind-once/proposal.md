## Why

The token-economy changes approved on 2026-12-09 add six turn kinds to the loop: `gate` (`coding-loop/FR-2158`), `verify` (`coding-loop/FR-2174`), `triage` (`coding-loop/FR-2175`), `brief` (`coding-loop/FR-2164`), `mutation_repair` (`coding-loop/FR-2177`) and the light review (`coding-loop/FR-2165`). Each also brings a check on what the turn returned. Today every kind is hand-coded in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, which is 6375 lines. `turn/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3370-3456`) builds one request for every coder-like kind. It always passes the coder's tools and `Prompt.note_schema/0`, and picks the model with an `if a.role == :fallback`. `launch/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3459-3468`) derives the launch kind from a task marker. The prompt, the model and what follows a kind are spread over separate functions: `Prompt.first`/`Prompt.next` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2284`), `Prompt.continue` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:4720`), `repair/6` and `escalate/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3820-3868`), `restart/6` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3870`), `Prompt.blocked` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5020`), `Prompt.answer` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6271`), `Prompt.rewrite` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6303`), `merge_turn/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1776`), `conflict_turn/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6124-6140`), `plan_split/5` and `planner_turn/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:4791-4866`), and the reviewer in `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`. Six more kinds written this way would put about 12 more branches into a runner that the two split changes are still trying to shrink.

Escalation is spread the same way. `repair/6` escalates a mechanical task when the session's model equals the mechanical model (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3821-3823`), and `escalate/5` strips the tier marker to find the next entry (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3843`). `restart/6` switches to the fallback entry. `route-each-task-by-its-tier` turns the first two into "climb one tier", but in runner code again.

The loop cannot use `lagrange_engine`'s agent or flow engine. `ops/layers.exs` puts `lagrange_loop` in the `library` layer, below `framework`, and the engine runs tenant work through Oban jobs, USD budgets and billing. So the declarations live in the loop itself and stay small: a behaviour, one module per kind, and one dispatch.

## What Changes

- **`coding-loop/FR-2179`: a turn kind is one declaration.** `Lagrange.Loop.Turn` is a behaviour. Each kind declares its role or tier entry, its tools, its prompt function, its verdict schema and check, and its next step on each outcome. `Lagrange.Loop.Turn.Registry` lists the kinds. The runner launches every model turn through one `Turn.run/4`, which reads the declaration. An unknown kind is refused when the loop starts, naming the kind.
- **`coding-loop/FR-2180`: the runner names no kind.** The thirteen kinds that exist today are migrated to declarations: `first`, `next`, `continue`, `repair`, `restart`, `escalate`, `blocked`, `answer`, `rewrite`, `merge`, `conflict`, `plan_split` and `review`. So is the `gate` runner turn, once `route-each-task-by-its-tier` has landed it. A structural test fails when `runner.ex` or its split modules match on a kind name outside the registry. Turn events keep their names and fields.
- **`coding-loop/FR-2181`: escalation is a declared ladder.** `loop: [ladder:]` names, for each tier, how many failed checks it takes and the next rung. The defaults are `mechanical: {2, :standard}`, `standard: {2, :deep}` and `deep: {:repairs, :restart}`. The count of failed checks per task and per tier is read from the event log, so a restart keeps it. The `restart` rung is the restart of `coding-loop/FR-004` on the fallback entry. The runner keeps no model comparison and no marker stripping.
- **Order.** The changes that add `triage`, `verify`, `brief`, `mutation_repair` and the light review gain this change in `depends_on`, so each kind lands as a declaration with no runner branch. `route-each-task-by-its-tier` lands first: its gate path is small, and holding back tier routing would delay the change that moves half the coder turns off opus.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2179` to `coding-loop/FR-2181` (added).

## Non-Goals

- Moving the loop onto `lagrange_engine` or its flows. That breaks the layer rule and brings tenant billing into an operator tool.
- A declaration language or DSL. A kind is a plain module with callbacks, and the registry is a list.
- New behaviour for any of the thirteen kinds. Prompts, models, events and outcomes stay as they are. Only where they are written changes.
- The verdict schema. `check-every-verdict-by-its-subjects` defines the subjects/answers schema that a kind's `check/2` uses.
- Model prices and limit families: `keep-one-model-table`.

## Metric

- `runner_branches_per_turn_kind`: functions and `case` or `if` arms in `runner.ex` and its split modules that name a kind. Baseline: 13 kinds, each written as its own path through `turn/4`, `attempt/4` and a prompt call (the list in Why). Target: 0 such branches, and each of the six new kinds lands with no added line in `runner.ex`. Guard: the loop's first-pass share and turns per closed task within 5% of the week before landing. Details in design.md, Observability.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and the split modules from `split-the-runner-by-responsibility` and `finish-the-runner-split-and-hold-its-state-in-one-struct`, which land first (`runner/turn.ex`, `runner/outcome.ex`, `runner/answer.ex`, `runner/base.ex`).
- New `packages/lagrange_loop/lib/lagrange/loop/turn.ex`, `turn/registry.ex`, `turn/ladder.ex` and one module per kind under `packages/lagrange_loop/lib/lagrange/loop/turn/`.
- `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex` becomes the `review` kind's module. `packages/lagrange_loop/lib/lagrange/loop/config.ex` gains `ladder:`.
- Approved changes that gain this change in `depends_on`: `check-a-task-is-ready-before-its-turn`, `brief-thin-tasks-for-sonnet`, `prove-cheap-tier-tests-catch-faults`.
- Products: none must change. `.gatehouse.exs` may set `loop: [ladder:]`.
