## Context

A gate step that needs another Mix project, environment or build starts a
child `mix`. Each site decides alone which `MIX_*` variables of its caller
the child keeps, and which `mix` it runs.

## Evidence (MEASURED 2026-11-24)

Read on `origin/main` at `526adf831`. `git grep` of `System.cmd("mix"`,
`System.cmd(mix`, `System.cmd(System.find_executable("mix")` and the shell
`exec` over `packages/gatehouse/lib` and `packages/gatehouse_openspec/lib`:
23 sites in 21 files. The environments they build:

| Site | `MIX_ENV` | unsets | sets |
|---|---|---|---|
| `packages/gatehouse/lib/gatehouse/commit_gate.ex:135` | inherited | `MIX_BUILD_PATH`, `MIX_BUILD_ROOT`, `MIX_LOCKFILE`, `MIX_EXS`, git env | `MIX_DEPS_PATH` (root `deps` when present), `LAGRANGE_PATH` |
| `packages/gatehouse/lib/gatehouse/mutation/runner.ex:232` | `test` | same four, as `false`; `GATEHOUSE_TEST_PASSES` | `MIX_DEPS_PATH`, `MUTATION_PIDFILE` |
| `packages/gatehouse/lib/gatehouse/tests/reach_replay.ex:363` | `test` | same as the mutation runner | same |
| `packages/gatehouse/lib/gatehouse/handback.ex:229` | inherited | the four and `MIX_DEPS_PATH` | `GATEHOUSE_HANDBACK` |
| `packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:242` | `test` | the four and `MIX_DEPS_PATH` | none |
| `packages/gatehouse/lib/gatehouse/usage_rules.ex:12` | `dev` | `MIX_BUILD_PATH` only | none |
| `packages/gatehouse/lib/gatehouse/compile_connected.ex:32` | inherited | none | `MIX_BUILD_PATH` root `_build/<env>`, `MIX_DEPS_PATH` root `deps` |
| `packages/gatehouse/lib/gatehouse/tests/load.ex:109` | `test` | none | `MIX_DEPS_PATH` when the dir is not the root |
| `packages/gatehouse/lib/gatehouse/tests/time_budget.ex:183` | `test` | none | none |
| `packages/gatehouse/lib/gatehouse/gates.ex:1724`, `:1791`; `packages/gatehouse/lib/gatehouse/steps.ex:440` | the gate env or `Mix.env()` | none | none |
| `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1908` | `test` | `GATEHOUSE_ACTOR`, `MIX_TEST_PARTITION` | the lane's env |
| `tests/quarantine.ex:379`, `tests/suite_checks.ex:270`, `:397`, `tests/repeat.ex:197`, `boundary_adopt.ex:438`, `open_spec/ash_verify/scenarios.ex:139`, `:227`, `open_spec/ash_verify/solo.ex:45`, `open_spec/land/steps.ex:116` | `test` or given | none | caller's list |

The executable: bare `"mix"` at 16 sites; `System.find_executable("mix") ||
"mix"` at `packages/gatehouse/lib/gatehouse/base_refresh.ex:73` and
`packages/gatehouse/lib/gatehouse/heavy_run/pull.ex:228`; `|| raise` at
`packages/gatehouse/lib/gatehouse/mutation/runner.ex:259`; a shell `exec`
so the lane's own `PATH` decides at `packages/gatehouse/lib/gatehouse/tests/lanes.ex:1957`;
a setting at `lagrange@a7591eb54:packages/gatehouse/lib/gatehouse/seat.ex:233` and an option at
`packages/gatehouse_openspec/lib/gatehouse/open_spec/warm.ex:175`.

Three spellings of the same isolation (`commit_gate.ex`, `mutation/runner.ex`
with `false`, `handback.ex` with a comprehension) and one partial one
(`usage_rules.ex`) show the rule was copied, not stated.

## Goals / Non-Goals

Goals: one module states the isolations; every site names one; no child
sees a different environment. Non-Goals: proposal.md.

## Decisions

### D1. The public interface

```elixir
defmodule Gatehouse.ChildMix do
  @moduledoc tier: :public

  @type isolation :: :inherit | :own_build | :own_build_and_deps
  @type env :: [{String.t(), String.t() | nil}]
  @type option ::
          {:mix_env, atom() | String.t() | nil}
          | {:deps, Path.t() | nil}
          | {:extra, env()}
          | {:mix, String.t()}
          | {:stderr, :merge | :drop}

  @spec env(isolation(), [option]) :: env()
  @spec cmd(Path.t(), [String.t()], [isolation: isolation()] ++ [option]) ::
          {String.t(), non_neg_integer()}
  @spec executable([option]) :: String.t()
end
```

- `:inherit` unsets nothing. `:own_build` unsets `MIX_BUILD_PATH`,
  `MIX_BUILD_ROOT`, `MIX_LOCKFILE` and `MIX_EXS`. `:own_build_and_deps`
  also unsets `MIX_DEPS_PATH`. Unset is always `nil`; `System.cmd/3` reads
  `false` the same way, so the mutation runner's child is unchanged.
- `mix_env:` adds `{"MIX_ENV", value}` first; `nil` (the default) leaves
  the caller's. `deps:` sets `MIX_DEPS_PATH` after the isolation's unsets.
  `extra:` is appended last and wins on a duplicate name, as the order of
  today's lists does.
- `executable/1` is `opts[:mix] || Gatehouse.Executable.command("mix")`.
  The `|| raise` site keeps its raise through `Gatehouse.Executable.find/1`;
  the shell `exec` site keeps its shell, since its point is the lane's
  `PATH`, and is listed in the seam row with that reason.

Rejected: one isolation for all. `load.ex` and `time_budget.ex` inherit the
build on purpose or by accident; this change cannot tell which, and
changing them is a behaviour change.

### D2. The rule

As `run-the-gates-git-calls-through-one-module` D2 for git: a
`mix_through_one_module` rule with `only_in/5`, matching a `System.cmd/2,3`
whose first argument is the literal `"mix"` and any call of
`System.find_executable("mix")`, over the two packages' `lib`, outside
`lib/gatehouse/child_mix.ex` and the seam row. The row starts with
`tests/lanes.ex` (the shell `exec`) and the sites a test injects a runner
for (`open_spec/ash_verify/scenarios.ex:53`, `open_spec/ash_verify/solo.ex:57`).

## Risks / Trade-offs

- The order of an env list matters when a name repeats; D1 keeps today's
  order (isolation, then `MIX_ENV`, then `deps:`, then `extra:`), and each
  moved site's test compares the full list.
- `Executable.command/1` returns the absolute path where a site passed the
  bare name; the file it runs is the same one `PATH` resolves.

## Reuse record

`Gatehouse.Executable`, `Gatehouse.SourceRules.only_in/5`, the `seams:`
file.
