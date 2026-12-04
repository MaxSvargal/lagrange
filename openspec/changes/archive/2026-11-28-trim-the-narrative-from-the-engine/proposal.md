## Why

`docs/agents/conventions.md:248-254` keeps a comment for a present trap only and a moduledoc to its job, contract and requirement id. `packages/lagrange_engine/lib` holds the most narrative of any package, measured on `main` today over its 55,681 lines of `.ex`:

- 2,203 `#` comment lines, 290 of them `⚠️` lines (half the tree's 571), and 28 requirement-id lines;
- 3,847 moduledoc lines and 2,114 `@doc` heredoc lines;
- over the budget: 5 moduledocs over 40 lines, 1 comment block over 12, 56 `⚠️` warnings over 3 lines (182 lines past it) and 25 blocks with more than one `⚠️`.

By directory, comment and moduledoc lines: `roles/` 344 and 525, `run/` 255 and 112, `workers/` 172 and 108, `changes/` 138 and 467, `profiles/` and `prompt/` 19 and 417, the files directly in `lib/lagrange/engine/` 1,151 and 1,295. An agent reading a module reads this text before its code.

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

- `packages/lagrange_engine/lib`: comments and moduledocs only.
- A lane editing the engine at the same time meets conflicts in comment lines only.

## Consumers

- RESHER: `config/config.exs` configures the packages it takes by path; it runs the same code, and its agents read shorter docs.
  Cost: none, no code change.
  Escape hatch: none needed.
- Axonn: takes the same packages; as RESHER.
  Cost: none.
  Escape hatch: none needed.
