## Why

Before a lane hands back, the runner runs its finish in code: `settle/3` runs the radius's `finish:` shell commands through `Lagrange.Loop.Finish.commands/3` (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:18-27`), and `review/3` then calls the reviewer and routes its verdict (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1113-1191`), both reached from `finish_change/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:949-979`). `finish:` accepts shell commands only. Two approved changes add finish steps: the scoped mutation run with its `mutation_repair` turn (`coding-loop/FR-2177`, `prove-cheap-tier-tests-catch-faults`) and the review report put into the reviewer's prompt (`coding-loop/FR-1632`, `check-access-in-every-review-and-task-record`). Written the way the finish is written today, each adds another hand-coded stage to `packages/lagrange_loop/lib/lagrange/loop/runner.ex:949-1232`, and every later step adds one more.

## What Changes

- **`coding-loop/FR-2185`: the finish is a declared list of steps.** Each radius's `finish:` entry becomes a list whose items are a shell command (a string, as today), `{:gate, NAME}` for a gatehouse step, `{:turn, KIND}` for a turn kind of `coding-loop/FR-2179`, or a named step of the loop: `:scoped_mutation`, `:review_report` or `:review`. A step answers `:ok`, red findings, a note for later steps, a park or a wait. Red findings go to the repair of `coding-loop/FR-641`, and the finish resumes at the step that was red. An unknown step is refused at load, naming it. The default named steps are `:scoped_mutation`, `:review_report` and `:review`, in that order. A list of strings only, today's form, runs those commands and then the default named steps. A list that names steps but leaves out `:review` gets `:review` appended, with a warning.
- **`coding-loop/FR-2186`: the runner names no finish step.** `settle/3` and `review/3` give way to one walker, `Lagrange.Loop.Finish.Steps.run/3`. A structural test fails when `runner.ex` or its split modules call a step's code directly. The events `finish_commands`, `scoped_mutation`, `reviewed` and `finish_parked` keep their names and fields.
- **Order.** `check-access-in-every-review-and-task-record` lands first, because its access checklist is a security fix. This change then moves its review report into a step. `prove-cheap-tier-tests-catch-faults` gains this change in `depends_on`, so the scoped mutation lands as a step with no runner code.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2185` and `coding-loop/FR-2186` (added).

## Non-Goals

- `finish: [merged:]` (`coding-loop/FR-1543`), the archive and the landing. They run after the review on the rebased head, and stay as they are.
- New behaviour for the commands or the review. Prompts, verdict routing, repair counts and events stay as they are.
- A review that can be turned off. `:review` is always in the list.

## Metric

- `finish_steps_in_runner`: finish steps written as code in `runner.ex` and its split modules. Baseline on 2026-12-09: 2 (commands and review), with 2 more planned (scoped mutation, review report). Target: 0, and the two planned steps land with no line in `runner.ex`. Guard: closed changes per week and review rounds per change within 5% of the week before landing.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`finish_change/5`, `settle/3`, `review/3`), `packages/lagrange_loop/lib/lagrange/loop/finish.ex`, new `packages/lagrange_loop/lib/lagrange/loop/finish/steps.ex` and one module per named step, `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`finish:` lists).
- Approved changes: `prove-cheap-tier-tests-catch-faults` gains this change in `depends_on`. `check-access-in-every-review-and-task-record` is depended on.
- Products: none must change. A `finish:` list of strings keeps working, with `:review` appended as today's finish does.
