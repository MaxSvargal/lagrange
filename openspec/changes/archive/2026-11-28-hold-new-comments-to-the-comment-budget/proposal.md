## Why

The comment budget in `docs/agents/conventions.md:248-254` (a moduledoc of 40 lines in `lib` and 25 in `test`, a comment block of 12 lines, one `⚠️` of at most 3 lines per block, `lint.comments:long` on a block that must stay long) is marked `(unenforced)`, and no step holds it:

- `check_comments` (`ops/lib/gates.ex:858-867`) reads only `packages/lagrange_gen/priv/base/**`. Its task, `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.check_comments.ex:5-9`, refuses a base-template comment that speaks about the generator (`platform/FR-217`); it never reads `packages/*/lib`.
- `Gatehouse.Complexity` counts moduledocs over 15 lines (`packages/gatehouse/lib/gatehouse/complexity.ex:22`) and never blocks (`:8`, `:32`).

Measured on `main` today over `packages/*/lib/**/*.ex` (vendor excluded): 9,228 `#` comment lines, 571 of them `⚠️` lines; 20,409 moduledoc lines and 11,725 `@doc` heredoc lines. Over the budget: 36 moduledocs over 40 lines (436 lines past it), 6 comment blocks over 12 lines, 112 `⚠️` warnings over 3 lines (371 lines past it) and 40 blocks with more than one `⚠️`. Without a check, a trim of the packages regrows.

The owner decided on 2026-11-28 that the rule refuses any over-budget block a diff touches, not only one it creates or grows, and that Mix task help pages are exempt.

## What Changes

- A source rule, `comment_budget` (`Ops.Gates.SourceRules.CommentBudget`, listed in `.gatehouse.exs` `source_rules: [modules:]`), refuses a block over the budget when the diff adds a line to it, in `packages/*/lib/**/*.ex` and `packages/*/test/**/*.exs`: a moduledoc over 40 lines in `lib` or 25 in `test`, a run of `#` lines over 12, a `⚠️` warning (its line to the end of its block) over 3 lines, a second `⚠️` in one block. A block holding `lint.comments:long`, a moduledoc with a `# lint.comments:long` line directly above it, and the moduledoc of a Mix task (its `mix help` page) pass. A requirement-id line such as `# gates/FR-028:` counts as a comment line and is never refused for its id. The diff is read as `Gatehouse.SourceRules.NewExports` reads it (`packages/gatehouse/lib/gatehouse/source_rules/new_exports.ex:38`): lines added since `HEAD`, untracked files whole.
- `mix ops.comment_budget PATH...` lists every overrun under the paths, touched or not.
- `mix ops.same_code REF PATH...` fails when a changed `.ex` or `.exs` file under the paths parses at `REF` and in the tree to different code once metadata and the text of `@moduledoc`, `@doc`, `@typedoc` and `@shortdoc` are set aside. A trim that changes code is refused by it.
- `docs/agents/conventions.md:254` reads `(check: comment_budget)`.

## Non-Goals

- `check_comments` and its scheduling: it keeps checking base templates, and `run-a-gates-cheap-tier-first` and `run-the-read-only-gate-steps-side-by-side` keep scheduling it.
- Judging what a comment says (restating code, decision history). No pattern separates those from a trap; the trims judge them.
- Trimming the existing overruns: the `trim-the-narrative-from-*` changes.
- `Gatehouse.Complexity`'s 15-line moduledoc row.

## Impact

- `ops/lib/gates/source_rules/comment_budget.ex`, `ops/lib/mix/tasks/ops.comment_budget.ex`, `ops/lib/mix/tasks/ops.same_code.ex` and their tests in `ops/test/gates/`.
- `.gatehouse.exs`: one module in `source_rules: [modules:]`.
- `docs/agents/conventions.md`: the budget's marker.
- A lane whose diff touches one of the blocks over budget trims that block in the same commit.

## Consumers

- RESHER: `.gatehouse.exs` lists its own `source_rules:` modules, and this rule is Lagrange's, in `ops`.
  Cost: none.
  Escape hatch: none needed.
- Axonn: as RESHER.
  Cost: none.
  Escape hatch: none needed.
