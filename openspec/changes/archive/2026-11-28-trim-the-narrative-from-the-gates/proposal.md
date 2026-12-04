## Why

`docs/agents/conventions.md:248-254` keeps a comment for a present trap only and a moduledoc to its job, contract and requirement id. Measured on `main` today over `.ex` files:

- `packages/gatehouse/lib` (49,956 lines): 1,146 `#` comment lines (70 requirement-id lines, no `⚠️`), 2,350 moduledoc lines and 1,469 `@doc` heredoc lines; one moduledoc over 40 lines and 3 comment blocks over 12. `tests/` holds 362 comment and 316 moduledoc lines, `heavy_run/` 126 and 125.
- `packages/gatehouse_openspec/lib` (22,367 lines): 285 `#` comment lines, 1,233 moduledoc lines and 445 `@doc` heredoc lines; one moduledoc over 40 lines.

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

- `packages/gatehouse/lib` and `packages/gatehouse_openspec/lib`: comments and moduledocs only. A check's moduledoc first line, which `Gatehouse.Steps` prints as the step's summary, is unchanged.
- A lane editing the gates at the same time meets conflicts in comment lines only.

## Consumers

- RESHER: `config/config.exs` configures the packages it takes by path; it runs the same code, and its agents read shorter docs.
  Cost: none, no code change.
  Escape hatch: none needed.
- Axonn: takes the same packages; as RESHER.
  Cost: none.
  Escape hatch: none needed.
