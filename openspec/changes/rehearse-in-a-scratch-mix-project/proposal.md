## Why

On 2026-11-25 train26-1124 went red in its rehearsal although no branch of it was at fault: the coder wrote the file the fixture task asks for, then ended its turn `partial` with `blocked: The checkout is not a Mix project: it has no mix.exs` (rows in design.md `## Evidence`). Five branches and eight changes waited on it.

- The rehearsal's scratch repository holds `.gatehouse.exs`, a marker and the fixture change, and no `mix.exs` (`lagrange@c5bd47342e:packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:426`).
- The coder's system prompt and its role prompt order `mix format` and `mix gatehouse.affected --since HEAD` before the end of every turn (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:20`, `packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:19`). Neither can run there, so every rehearsal turn meets two failing commands and the rehearsal passes or fails by how the model words its closing note.
- A `partial` note parks the task (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2087`), and a parked task ends the rehearsal `waiting` with no record.

### Open changes matched

- `tell-the-coder-what-is-not-a-blocker` (main, approved, `coding-loop/FR-777` to `coding-loop/FR-780`, not built): changes what a blocked note means. A command that cannot run at all stays a fair thing to report; this change makes the commands run.
- `keep-rehearsal-runs-out-of-the-loop-database` (main, approved): where a rehearsal's rows go, not what its scratch repository holds.
- `rehearse-a-change-on-the-loop-host` (main, approved): where a rehearsal runs, not what its scratch repository holds.

## What Changes

- **The rehearsal's scratch repository is a Mix project** (`coding-loop/FR-869`): it gains a `mix.exs` with no dependency, a `.formatter.exs` and a `.gitignore`, and a `gatehouse.affected` alias that selects nothing, because the project has no tests. Both ordered commands exit 0 there, and a build adds nothing to the task's diff.

## Non-Goals

- The coder's prompts, the closing note's schema and how the runner judges a `partial` or `blocked` note.
- The fixture task, the models, and what a rehearsal records.
- Retrying a rehearsal that did not converge.
- `lagrange-rehearse` and its role: the wrapper ran the checkout and account it should.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-869` (added).

## Metric

- Rehearsal turns whose closing note reports a missing Mix project: 32 of 32 sessions met a failing ordered command and 3 of 32 ended `partial` from 2026-11-18 to 2026-11-24 (design.md). Target 0 of the first 20 turns after it lands, counted by task 2.2.

## Impact

- App: lagrange_loop.
- Code: `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex` (the scratch repository).
- Tests: new `packages/lagrange_loop/test/lagrange/loop/rehearsal_scratch_mix_test.exs`.
- A `.formatter.exs` in the scratch repository also makes the runner's pre-gate format run there, one short `mix format` per rehearsal.

## Assumptions

- `mix` is on the PATH of the coder's turn, as it is in every loop.

## Consumers

- None in code: the scratch repository is internal to the rehearsal.
