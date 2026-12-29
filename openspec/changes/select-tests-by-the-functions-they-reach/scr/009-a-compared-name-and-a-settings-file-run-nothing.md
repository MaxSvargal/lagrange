# SCR-009: a compared task name, a settings file and a named mix.exs run nothing

Status: accepted

Recommended: accept; a Mix task's name in a pattern is no edge, an evaluated file is code only when its calls can run something it names, and a `mix.exs` a file names is a leaf.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: requirement too wide to serve its purpose
Criterion: `testing/FR-1296` (the edges), against the acceptance check of task 5.2 (design.md, Decision 8)
Iterations affected: 0
Cost to date on this criterion: not measured

## Current text

specs/testing/spec.md, `testing/FR-1296`:

> - a string literal equal to the name of a Mix task that a module of the
>   graph defines (`Mix.Tasks.A.B` is named `a.b`) SHALL reach all of that
>   module;

> - a literal that names a file, or a glob without `**`, SHALL reach each
>   matched file as a leaf with no out-edges, unless the naming code
>   evaluates or compiles files and the matched file defines a module or
>   makes a call (a remote call, an `import` or a `use`, or a local call other
>   than the forms that build a value), in which case it SHALL reach the
>   matched files' top-level code and all of their modules.

## Why the loop cannot satisfy it

The text makes three kinds of ordinary code reach most of the repository
(MEASURED 2026-12-29 at `855bf95f8b`). The own reach p50 was 251 files on
2026-11-17 and is 8089 now, of 8357 at most.

- `.gatehouse.exs:259` reads the operating system
  (`match?({:unix, :darwin}, :os.type())`, commit `aa17e236b6`). That is a
  call, so the settings file counts as code and reaches the 54 modules and
  52 task names it lists.
- `Gatehouse.HeavyRun.Seat.kind/1` matches `["mix", "gatehouse.step", name | _]`
  (commit `179fb351f4`). The pattern compares the name and runs nothing,
  yet it reaches the task, and through it every gate step.
- 103 files name `mix.exs`, many of them to write one into a scratch
  directory. Where the naming code evaluates files, each reaches the root
  `mix.exs` as code, and through its aliases the gate steps of `ops`. The
  module mode gives `mix.exs` no edge.

Any later line of the same kinds does it again, so changing these lines
does not hold.

## Fault layer

Spec

## Proposed replacement

> - a string literal equal to the name of a Mix task that a module of the
>   graph defines (`Mix.Tasks.A.B` is named `a.b`) SHALL reach all of that
>   module, unless it stands in a pattern, which compares the name and
>   runs nothing;

> - a literal that names a file, or a glob without `**`, SHALL reach each
>   matched file as a leaf with no out-edges, unless the naming code
>   evaluates or compiles files and the matched file, not a `mix.exs`,
>   defines a module, evaluates files, has an `import` or a `use`, calls a
>   function of the repository, or makes a call handed something it can
>   run (a module, a variable, a capture, a function, a path or a task
>   name), in which case it SHALL reach the matched files' top-level code
>   and all of their modules.

No new scenario: `reach_test.exs` grades each clause with a test that
names no scenario, as SCR-001 did, so the scenario list is unchanged.

## Behavior change?

**YES**

Under `GATEHOUSE_CLOSURE=node` fewer tests are selected. The module mode,
the default, is unchanged.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (the two bullets above)
- [x] design.md (Decisions 2, 3, 7 and 8)
- [x] tasks.md (task 1.7)
- [ ] task 4.1's replay runs on the new rules before task 5.2

## Alternatives considered

- Reword the lines: rejected, the next harmless line brings the reach
  back, and `.gatehouse.exs` is the person's file.
- Treat every evaluated settings file as data: rejected, a settings file
  that calls repository code does run it.
- Name the exceptions in the settings, as `inert_uses` does: rejected, the
  parser can tell these cases apart, so a list would only add upkeep.

## Risk

A `mix.exs` whose alias runs repository code is no longer followed from a
test that evaluates it. The module mode has the same gap today. A change
to the `mix.exs` itself still selects the test.

## Decision

By: orchestrator, under the owner's standing permissions 12 and 13
Date: 2026-12-29
Rationale: the change is contained and tooling only, the default mode does not move, and the replay of task 4.1 still has to report no miss before the default changes.
