## Context

The gate packages run git for bases, diffs, trees, worktrees, refs, notes
and id claims. Every file that needs it writes a private helper around
`System.cmd/3`, so a reader learns the error contract of git once per file
and a hot step pays a `PATH` search per call.

## Evidence (MEASURED 2026-11-24)

Read on `origin/main` at `526adf831` with `git grep` over
`packages/gatehouse/lib` and `packages/gatehouse_openspec/lib`.

| Measure | Count |
|---|---|
| `System.cmd("git"` sites | 144 (98 in `gatehouse`, 46 in `gatehouse_openspec`) |
| files holding such a site | 94 |
| files defining a private `git`/`git_lines` runner | 39 (40 helpers; `bookkeeping/lower.ex` has `git/2` and `git!/2`) |
| sites picking the executable through `Gatehouse.Executable.command/1` | 4 (`events/context.ex:130`, `handback/reap.ex:106`, `worktree_removal.ex:42`, `:58`) |
| sites picking it through `Config.override(:git)` | 2 (`worktrees.ex:150`, `shellcheck.ex:28`) |
| sites taking it as a parameter | 3 (`open_spec/lane_done.ex:137`, `open_spec/lane_push.ex:178`, `tests/reach_replay.ex:274`) |
| helpers memoizing through `SourceCache.once/2` | 2 (`source_rules/new_exports.ex:234`, `source_rules/test_hygiene.ex:301`) |

The result shapes of the 40 helpers:

| Shape | Example |
|---|---|
| raw `{out, status}` | `packages/gatehouse/lib/gatehouse/gates.ex:1304`, `packages/gatehouse/lib/gatehouse/maintain.ex:297`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/renumber.ex:232` |
| raw, output trimmed | `packages/gatehouse/lib/gatehouse/githooks.ex:98`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:177` |
| `{:ok, trimmed}` or `{:error, text}` | `packages/gatehouse/lib/gatehouse/base.ex:562`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:336` |
| `{:ok, untrimmed}` or `{:error, text}` | `packages/gatehouse/lib/gatehouse/changed_files.ex:28`, `packages/gatehouse/lib/gatehouse/tests/risk.ex:89` |
| `{:ok, trimmed}` or `:error` | `packages/gatehouse/lib/gatehouse/handback.ex:441`, `packages/gatehouse/lib/gatehouse/lane_report.ex:268` |
| `:ok` or `{:error, text}` | `packages/gatehouse/lib/gatehouse/heavy_run/pull.ex:209`, `packages/gatehouse/lib/gatehouse/review/benchmark.ex:218` |
| string or `nil` | `packages/gatehouse/lib/gatehouse/friction.ex:76`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_reservations.ex:218` |
| lines | `packages/gatehouse/lib/gatehouse/mutation/scope.ex:195`, `packages/gatehouse/lib/gatehouse/review/diff.ex:58` |
| lines, crash on failure | `packages/gatehouse/lib/gatehouse/tests/affected.ex:361` |
| raw, rescued to `{"", 1}` | `packages/gatehouse/lib/gatehouse/catches.ex:318` |

Nine of the 39 files have no test that names their module
(`Ceilings`, `ChangedFiles`, `CommitGate`, `Mutation.Scope`,
`Review.Benchmark`, `OpenSpec.IdClaims`, `OpenSpec.IdReservations`,
`OpenSpec.PersonBranches`, `OpenSpec.PersonMigration`); their move needs a
characterization test first.

Seven modules compute "files changed since a commit" with their own
`git diff --name-only` beside `Gatehouse.ChangedFiles.list/2` and
`Gatehouse.Base.changes/2` (`packages/gatehouse/lib/gatehouse/gates.ex:1571`, `handback.ex:295`,
`tests/affected.ex:346`, `review/diff.ex:29`, `merge_drivers.ex:102`,
`open_spec/lane.ex:151`, `open_spec/renumber.ex:95`). That is the run
context of `rebuild-the-gates-on-one-check-kernel` (`verification/FR-1285`)
and stays there.

## Goals / Non-Goals

Goals: one module runs git for both gate packages; every helper's callers
see the same values as today; the executable is found once per `PATH`.

Non-Goals: see proposal.md. No call changes its argv, its exit handling or
its output.

## Decisions

### D1. The public interface

```elixir
defmodule Gatehouse.Git do
  @moduledoc tier: :public

  @type option ::
          {:env, [{String.t(), String.t() | nil}]}
          | {:git, String.t()}
          | {:stderr, :merge | :drop}
          | {:trim, :none | :trailing | :both}
  @type error :: %{args: [String.t()], status: non_neg_integer(), output: String.t()}

  @spec cmd(Path.t(), [String.t()], [option]) :: {String.t(), non_neg_integer()}
  @spec run(Path.t(), [String.t()], [option]) :: {:ok, String.t()} | {:error, error}
  @spec lines(Path.t(), [String.t()], [option]) :: {:ok, [String.t()]} | {:error, error}
  @spec executable([option]) :: String.t()
end
```

- `cmd/3` is `System.cmd(executable(opts), args, cd: dir, env:, stderr_to_stdout:)`
  and returns its tuple untouched. Defaults: `stderr: :merge` (every helper
  but `tests/affected.ex:361` merges), `env: []`.
- `run/3` returns `{:ok, out}` on status 0, trimmed per `trim:` (default
  `:none`), else `{:error, error}`.
- `lines/3` splits a 0-status output on `"\n"` with `trim: true`.
- `executable/1` is `opts[:git] || Config.override(:git) ||
  Gatehouse.Executable.command("git")`. Today's override readers keep
  working; the bare-name sites gain the cached path, which names the same
  file (`Executable.find/1` is `System.find_executable/1`, memoized).
- A helper keeps its own name and its last line of adaptation (for example
  `{:ok, _} -> ...; {:error, %{output: o}} -> {:error, "git failed: " <> o}`)
  where its callers read a shape `Gatehouse.Git` does not return. Helpers
  that only forwarded are deleted.

Rejected: one shape for all callers now. Callers branch on `:error`,
`nil`, a raise or a status; folding them is a behaviour change per caller.

### D2. The rule

`Gatehouse.SourceRules.OutsideCalls` already holds `req_through_http`
with `only_in/5` (`packages/gatehouse/lib/gatehouse/source_rules/outside_calls.ex:32`).
A sibling rule `git_through_one_module` matches a `System.cmd/2,3` whose
first argument is the literal `"git"`, a call of
`Gatehouse.Executable.command("git")` or `Config.override(:git)`, over
`packages/gatehouse/lib/**` and `packages/gatehouse_openspec/lib/**`,
outside `lib/gatehouse/git.ex` and the files the `git_through_one_module`
row of `ops/seams.exs` lists. The row starts with every file that still
holds an inline call after task 3.2 and only shrinks.

### D3. Order of the moves

The module and its test land first; the helpers move in three groups by
package area, each green on its own; the rule lands last, written from the
tree the moves leave.

## Risks / Trade-offs

- A helper that used `cd:` and one that used `["-C", dir | args]` behave
  the same unless `dir` does not exist: `cd:` raises, `-C` returns status
  128. `cmd/3` uses `cd:`; a `-C` helper keeps `-C` in its args.
- `catches.ex:318` rescues a raise to `{"", 1}`; it keeps its `rescue`.
- `id_claims.ex:191` runs git inside `Task.async` with a timeout; the call
  inside moves, the task and timeout stay.

## Reuse record

`Gatehouse.Executable` for the path, `Gatehouse.SourceRules.only_in/5` for
the rule, the `seams:` file for the exceptions. Nothing new besides
`Gatehouse.Git`.
