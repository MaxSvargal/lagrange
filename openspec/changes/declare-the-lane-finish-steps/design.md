## Context

`finish_change/5` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:949-979`) runs the finish gate, then calls `settle/3`. `settle/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1113-1125`) runs `Finish.commands/3` (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:18-27`), which runs the radius's `finish:` strings in `sh -c` and turns each failure into a finding. Findings go to `fix/6` with `&settle/3` as the continuation, so a repaired finish starts over from the first command. With no findings, `settle/3` calls `review/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1127-1191`), which calls `Reviewer.review/3`, records `reviewed`, and routes the verdict to the archive, a park, a wait or `fix/6` with `&review/3`. The continuation-passing shape already exists. It is just written out by hand for each step.

## Goals / Non-Goals

Goals: a finish step is a list item. The two planned steps land without runner code. Today's events and routing are unchanged.

Non-goals: see proposal.md.

## Decisions

- **D1. One walker over a list, with steps as modules.** `Finish.Steps.run(st, change, k)` walks the radius's list. A named step is a module with `run(ctx) :: answer`. Strings and `{:gate, _}` are two built-in modules. `{:turn, KIND}` runs `Turn.run/4` of `coding-loop/FR-2179` and maps the kind's `next/2` to an answer. The walker holds the continuation: red findings call `fix/6` with a continuation that resumes at index i.
- **D2. Resume at the red step, not at the start.** Today a repaired command restarts the command list. With a mutation run and a review in the same list, restarting means a second mutation run after a review repair. Resuming at the red step is cheaper. It is also what `review/3` does today, since it re-enters `&review/3`, not `&settle/3`. A repair that breaks an earlier step is still caught: the finish gate and `finish: [merged:]` run again before landing.
- **D3. Notes, not shared state.** The review report reaches the review as a note, a key-value pair carried in the walker's context. No step reads another step's module, and the order in the list is the only coupling.
- **D4. The review cannot be dropped.** The user rule allows tolerating a defect, but shipping unreviewed code risks harm. `:review` is appended when missing, with a warning, and never refused, so an old config keeps loading.
- **D5. Strings-only lists get the defaults.** Every product config today is strings-only (`./.gatehouse.exs:202` sets `critical: ["mix gatehouse.mutate"]`). Treating such a list as "commands, then default steps" keeps those configs' behaviour, and gives them the scoped mutation and report when those land.
- **D6. Order.** `check-access-in-every-review-and-task-record` is a security fix and is not held back. Its report code is written in `review/3` and moved here by task 2.1. `prove-cheap-tier-tests-catch-faults` already waits on the turn kinds, so it also waits on this change, and lands its scoped mutation as a step.

## Risks / Trade-offs

- [Resuming at the red step skips a command a repair broke] -> the finish gate before landing and `finish: [merged:]` re-run the full checks. `FR-2185/S1` pins the order.
- [A product's `.gatehouse.exs` mixes strings and named steps wrongly] -> the load refusal names the radius and the step (`FR-2185/S3`).
- [Event drift from the move] -> `FR-2186/S2` replays a recorded finish and compares event names, order and fields.

## Forward review

### Related changes

- `declare-each-turn-kind-once`: depended on. `{:turn, KIND}` uses its registry and `Turn.run/4`.
- `check-access-in-every-review-and-task-record`: depended on. Its review report (`coding-loop/FR-1632`) becomes the `:review_report` step.
- `prove-cheap-tier-tests-catch-faults`: gains this change in `depends_on`. Its scoped mutation and `mutation_repair` turn (`coding-loop/FR-2177`) land as the `:scoped_mutation` step.
- `check-every-verdict-by-its-subjects`: independent. The `:review` step's check is the review kind's `check/2`.
- `finish-the-runner-split-and-hold-its-state-in-one-struct`: comes first through `declare-each-turn-kind-once`. The walker reads the run struct.

### Options

Two-way door: the list form is config the loop owns, and the walker is internal. Going back means inlining the steps again.

| Option | Cost now | Cost at 10x steps | Risk | Lines |
|---|---|---|---|---|
| Declared list and walker (chosen) | one walker, step modules | one module per step | resume order | ~300 |
| Add each step to `settle/3`/`review/3` by hand | none | one runner stage per step | runner growth | ~80 per step |
| Fold the finish into turn kinds only | reuse | shell commands as fake turns | misfit: most steps start no session | ~250 |

Switch if: steps start needing branches (run B only when A gave a note). Then the list gains a condition, not code in the runner.

### Load and time budget

No new work: the same commands, mutation run and review, in the same order. Resuming at the red step saves a rerun of earlier steps after each repair.

### Complexity

O(steps) per finish pass, with at most `repairs` passes, as today.

### Resource bounds

`:scoped_mutation` runs under the heavy-run slot as `coding-loop/FR-2177` sets. Commands keep their `sh -c` run with no new limit.

### Recursion and re-entry

The walker re-enters at index i after a repair. The repair count of `coding-loop/FR-641` and `review_rounds` bound it, as today.

### Failure and degraded mode

A failing step that is not a check (the report times out, the mutation run fails) answers as its requirement says: the report is named in the prompt, and the mutation records `scoped_mutation_failed`. Neither stops the finish.

### Security and tenancy

The review always runs (D4). Commands run in the lane's worktree as today.

### Public interface

`loop: [finish:]` accepts lists with named steps and tuples. Strings-only lists keep working (D5). `Finish.commands/3` stays as the string step's body.

### Observability

Metric `finish_steps_in_runner`:
- Baseline: 2 on 2026-12-09 (`settle/3`, `review/3`), with 2 more planned.
- Target: 0. `FR-2186/S1` fails on any new one.
- Guards: closed changes per week and review rounds per change within 5% of the week before landing. Same events (`FR-2186/S2`).

### Second and third step

Next: `{:turn, :light_review}` for `coding-loop/FR-2165` and an access step, each as a list item. At 10x steps, a step may need a condition on an earlier note. That is a field on the item, not runner code.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/finish.ex:18-27`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:949-979`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1113-1191`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:32-33`,
`./.gatehouse.exs:202`.
