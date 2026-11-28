## Why

`docs/agents/conventions.md:248-254` keeps a comment for a present trap only and a moduledoc to its job, contract and requirement id. Measured on `main` today over `.ex` files under each `lib` (lines; `#` comment lines; `⚠️` lines; moduledoc lines; `@doc` heredoc lines):

- `lagrange_storage` 6,679; 366; 82; 585; 864, with 4 moduledocs over 40 lines and 10 `⚠️` warnings over 3. `lagrange_site` 2,931; 211; 16; 284; 159.
- `lagrange_web_kit` 9,655; 423; 14; 917; 398, with 3 moduledocs over 40 lines. `lagrange_admin_kit` 13,235; 113; 0; 490; 112.
- `lagrange_model_access` 12,734; 467; 1; 634; 1,024. `lagrange_resource` 7,146; 86; 5; 785; 197, with 3 moduledocs over 40 lines.
- The rest together (`lagrange_gen`, `lagrange_host`, `lagrange_billing`, `lagrange_browser`, `lagrange_canvas`, `lagrange_test_kit`, `lagrange_payments`, `lagrange_app`, `lagrange_ai`, `lagrange_observability`, `live_optimistic`): 418 comment lines and 2,229 moduledoc lines, with 4 moduledocs over 40 lines.

`lagrange_storage` has the highest share of `⚠️` lines to code in the tree.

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

- The `lib` of the packages named above: comments and moduledocs only. `packages/vendor` is not touched.
- A lane editing one of them at the same time meets conflicts in comment lines only.

## Consumers

- RESHER: `config/config.exs` configures the packages it takes by path; it runs the same code, and its agents read shorter docs.
  Cost: none, no code change.
  Escape hatch: none needed.
- Axonn: takes the same packages; as RESHER.
  Cost: none.
  Escape hatch: none needed.
