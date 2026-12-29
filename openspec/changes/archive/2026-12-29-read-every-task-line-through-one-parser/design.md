## Context

The task list of a change is the loop's unit of work, the archive's
readiness test and the ledger an agent's diff is checked against. One
public module reads a task line; four others re-derive it.

## Evidence (MEASURED 2026-11-24)

Read on `origin/main` at `526adf831`.

- `git grep -n '~r.*- \\\['` over `packages/*/lib` finds seven task-line
  regexes: the five of proposal.md, `packages/gatehouse/lib/gatehouse/merge_drivers.ex:21`
  and `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3652`.
- `Gatehouse.OpenSpec.Tasks` callers: `packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex:331` and `:361`,
  `roadmap.ex:58`, `pending_graders.ex:47`, `mutation_recorder.ex:194`,
  `mutation_recorder.ex:201`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex:18`, `metrics/history.ex:12`,
  `task_commit.ex:31`.
- `ArchiveReady.tasks/2`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:81-93`):
  `boxes` holds only `" "`, `"x"` and `"X"`; `open` counts `" "`. A body of
  `- [x] 1.1 a` and `- [~] 1.2 b` gives `boxes == ["x"]`, `open == 0`, and
  the change passes this reason.
- `TaskLedger.parse/1`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:202`):
  a `- [~]` line matches no task, so it is a note of the task above when
  indented and a break otherwise.
- `Status` reads `[~]` as `:in_progress` and skips it when it checks
  ticked tasks (`packages/gatehouse_openspec/lib/gatehouse/open_spec/status.ex:331`).
- Tests: `archive_ready_test.exs`, `task_ledger_test.exs` and
  `person_files_test.exs` hold no `[~]` line
  (`git grep -n '~\]'` over them is empty), and no test names
  `Gatehouse.OpenSpec.Tasks` except `ready_test.exs`. The `[~]` and indent
  behaviour of each caller needs a characterization test first.

## Decisions

### D1. The public interface

```elixir
defmodule Gatehouse.OpenSpec.Tasks do
  @type box :: :open | :ticked | :in_progress
  @type line :: %{
          box: box(),
          id: String.t() | nil,
          text: String.t(),
          indent: non_neg_integer(),
          lead: String.t()
        }
  @type task :: %{
          box: box(),
          id: String.t() | nil,
          text: String.t(),
          line: pos_integer(),
          markers: %{String.t() => String.t()},
          indent: non_neg_integer(),
          lead: String.t()
        }

  @spec line(String.t()) :: line() | nil
  @spec parse(String.t() | nil) :: [task()]
end
```

`indent` is the count of leading spaces; `lead` is the line up to the
first character of `text` (`"- [x] 1.2 "`), so `lead <> text` rebuilds the
line. Existing keys keep their values; callers that pattern-match on the
three old keys are unaffected.

### D2. Each caller keeps its result

- `ArchiveReady.tasks/2`: `Tasks.parse(body) |> Enum.reject(&(&1.box == :in_progress))`,
  then the same counts and messages.
- `TaskLedger.parse/1`: a `line/1` result with `:in_progress` is handled as
  today's no-match branch; ticked is `box == :ticked`.
- `PersonFiles` and `PersonMigration.Tasks`: keep results with `indent == 0`
  and an `id`; `PersonMigration` writes `lead <> new_text`. `PersonFiles`'
  regex requires whitespace after the number and text after it; the move
  keeps a filter for an empty `text`.

### D3. Open question for the person

Should `- [~]` count as open for `ArchiveReady` and as a task for
`TaskLedger`? Reading it as open would refuse an archive with an
in-progress task, which `Status` already treats as unfinished. This change
does not decide it; after it, the answer is a one-line edit in each module.

## Risks / Trade-offs

- `TaskLedger.parse/1` also keeps notes under a task; the move changes only
  how the task line is recognised, and the characterization test covers an
  indented note under a `[~]` line.
- A regex difference not listed above (for example `\.?` after the number)
  would change a caller's result; each caller's characterization cases are
  written from its regex before the move.

## Reuse record

`Gatehouse.OpenSpec.Tasks` as it is, plus two keys.
