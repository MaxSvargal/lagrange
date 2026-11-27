## 1. The budget rule

- [x] 1.1 Write a test first in `ops/test/gates/comment_budget_test.exs`, in a temporary git repository shaped like `packages/gatehouse/test/gatehouse/source_rules/new_exports_test.exs`: a diff that adds a 13-line `#` block, a 41-line `lib` moduledoc, a 26-line `test` moduledoc, a 4-line `⚠️` warning and a block with two `⚠️` gets one `comment_budget` finding each, at the block's first line; a 13-line block holding `lint.comments:long`, a moduledoc with `# lint.comments:long` directly above it, a 60-line moduledoc in `lib/mix/tasks/` and a 14-line block the diff does not touch get none. It is red with no rule. Then add `Ops.Gates.SourceRules.CommentBudget` in `ops/lib/gates/source_rules/comment_budget.ex` with a public `overruns(root, files)`, list it in `.gatehouse.exs` after `Gatehouse.SourceRules.NewExports`, and change `docs/agents/conventions.md:254` to `(check: comment_budget)`. Verify `cd ops && mix test test/gates/comment_budget_test.exs` and `mix gatehouse.step source_rules`. {tokens: 45000}
  Fault-injection: counted a comment block as one line shorter; the 13-line case and the lib-wide case went red (2 of 4 failed), reverted.
  Caught-by: `ops/test/gates/comment_budget_test.exs`.
- [x] 1.2 Write a test first in the same file: `mix ops.comment_budget packages/pkg` over a tree with two overruns no diff touches prints both as `path:line: ...` and raises; over a tree with none it prints one pass line. It is red with no task. Then add `ops/lib/mix/tasks/ops.comment_budget.ex` calling `overruns/2` on every `.ex` and `.exs` file under the paths. Verify the test file, and record the count `mix ops.comment_budget packages` prints in this task's note. {tokens: 15000}
  Note: `mix ops.comment_budget packages` prints 405 overruns today (tests, ⚠️ and moduledocs included).
  Fault-injection: the task passed no files to overruns/2; the two-overrun case went red (3 of 4 passed), reverted.
  Caught-by: `ops/test/gates/comment_budget_test.exs`.

## 2. A trim changes no code

- [x] 2.1 Write a test first in `ops/test/gates/same_code_test.exs`, in a temporary git repository: a commit that deletes comment lines and shortens a `@moduledoc` and a `@doc` passes `mix ops.same_code HEAD~1 lib`; one that also changes one expression, deletes a function or edits an Ash `description(...)` fails naming the file. It is red with no task. Then add `ops/lib/mix/tasks/ops.same_code.ex`: for each `.ex` and `.exs` file changed under the paths since `REF`, it compares `Code.string_to_quoted!/2` of the file at `REF` (`git show`) and in the tree, with metadata dropped and the string of each `@moduledoc`, `@doc`, `@typedoc` and `@shortdoc` replaced by one placeholder; a keyword value such as `@moduledoc tier: :internal` stays code. Verify `cd ops && mix test test/gates/same_code_test.exs`. {tokens: 30000}
  Fault-injection: stopped replacing doc strings (metadata only); the trim case went red (1 of 2 passed), reverted.
  Caught-by: `ops/test/gates/same_code_test.exs`.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit hold-new-comments-to-the-comment-budget --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
  Verify: task_commit exited 0 (committed c880145c).
