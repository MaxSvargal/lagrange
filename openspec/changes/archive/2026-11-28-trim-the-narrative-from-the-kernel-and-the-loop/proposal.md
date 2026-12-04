## Why

`docs/agents/conventions.md:248-254` keeps a comment for a present trap only and a moduledoc to its job, contract and requirement id. Measured on `main` today over `.ex` files:

- `packages/lagrange_kernel/lib` (37,893 lines): 1,002 `#` comment lines (11 `⚠️`, 4 requirement-id lines), 2,695 moduledoc lines and 991 `@doc` heredoc lines; one moduledoc over 40 lines and one `⚠️` warning over 3. `accounts/` alone holds 410 comment and 913 moduledoc lines.
- `packages/lagrange_loop/lib` (31,170 lines): 533 `#` comment lines (71 requirement-id lines), 1,359 moduledoc lines and 1,016 `@doc` heredoc lines. Its two longest moduledocs are the tree's longest: 213 lines in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:4` (the `mix help lagrange.loop` page) and 104 in `packages/lagrange_loop/lib/lagrange/loop/config.ex:2`.

## What Changes

Comments and docs only, by one set of rules:

- A `#` comment that restates the code beside it, the moduledoc, an Ash `description`, a spec or a `tasks.md`, or records a decision or its history, is deleted. A comment that names a present trap the code cannot show stays, under one `⚠️` of at most 3 lines per block.
- A moduledoc keeps its first sentence unchanged (the codemap and `Gatehouse.Steps` read it), its contract, its requirement ids, its `tier:` tag and every `iex>` example, within 40 lines. A Mix task's moduledoc keeps its usage lines.
- Every requirement-id citation stays, so the `cited ids` counts do not move. Every block holding `lint.comments:long` stays.
- No code changes: no expression, Ash `description`, `@shortdoc`, string literal or `.exs` file. `mix ops.same_code`, from `hold-new-comments-to-the-comment-budget`, proves it for each task.

## Non-Goals

- Ash `description` text, `@shortdoc`, `usage-rules.md` and `docs/`: they are read by tools and people outside the source.
- Code, names or structure, even where a comment points at a simplification.
- Comments under `test/`: a change of their own.

## Impact

- `packages/lagrange_kernel/lib` and `packages/lagrange_loop/lib`: comments and moduledocs only.
- `mix help lagrange.loop` prints a shorter page that keeps every usage line.

## Consumers

- RESHER: `config/config.exs` configures the packages it takes by path; it runs the same code, and its agents read shorter docs.
  Cost: none, no code change.
  Escape hatch: none needed.
- Axonn: takes the same packages; as RESHER.
  Cost: none.
  Escape hatch: none needed.
