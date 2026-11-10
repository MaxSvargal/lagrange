## Context

`Lagrange.Loop.Tasks.pick/2` runs once, on the worktree cut from the
base, before any task starts, and records a `skipped` event for a task
with `skip_reason/2` (`coding-loop/FR-235`). `Roadmap.build/2` gives each
change its `open_dependencies`. `Gatehouse.OpenSpec.Tasks.parse/1`
reads a task's text and its `{key: value}` markers, `{tokens: N}`
among them. The plan check already reports a missing estimate for a
plan run (`Lagrange.Loop.PlanCheck`).

## Decisions

### D1. One module in `gatehouse_openspec`, read by both callers

`Gatehouse.OpenSpec.Ready` returns findings
`%{change, task, kind, level, message}` with `kind` one of `:mix_task`,
`:waits`, `:depends`, `:estimate`, and `level` `:error` (the task cannot
run on this tree) or `:warning`. The loop's waits-for-a-change rule moves
into it, so approval and the loop read one rule.

### D2. A Mix task is defined when the tree says so, with no compile

A name is defined when any of these holds: `git grep` finds
`defmodule Mix.Tasks.<Name>` in the tree (tracked or not), a `deps/`
directory holds `lib/mix/tasks/<name>.ex`, a `mix.exs` has a key of that
name (an alias), `Mix.Task.get/1` knows it in the running VM (Elixir's
own tasks), or a task of the change outside a Verify text names it
(the change creates it). A tree where `git grep` does not run reports no
Mix finding.

### D3. Verify text runs from "Verify" to "Fault-injection plan"

Only backticked `mix NAME` commands in that part count, so a task that
describes the task it adds is not a finding.

### D4. The loop parks, approval reports

`Tasks.pick/2` skips a task with an `:error` finding of kind `:mix_task`
or `:waits`; the reason is the finding's message. `approve` adds
`ready:` to its result and prints one line per finding; the exit status
does not change.

## Reuse record

- `skip_reason/2`'s attended rule, `skipped` events and the `waiting`
  outcome are unchanged; only the waits rule moves.
- `Roadmap.build/2` gives `depends_on`; the parser gives markers.

## Enforcement

`verification/FR-1178/S1` to `S5` in
`packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs`,
`S6` in `packages/lagrange_loop/test/lagrange/loop/ready_skip_test.exs`.

## Risks

- A Mix task installed as a global archive reads as unknown. The message
  names the task, so the person sees which.

## Open Questions

None.
