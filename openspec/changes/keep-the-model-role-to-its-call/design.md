## Context

`Lagrange.Engine.Roles.Model` (`tier: :public`) makes every model call a
role makes. `Roles.Base` calls `complete/4`; `Roles.PromptSections` reads
the session rules to decide what a resumed prompt carries. This change
moves two rule blocks out of the call module, whole, and changes no
behaviour.

## Evidence (MEASURED 2026-11-24)

On `origin/main` 526adf831, `packages/lagrange_engine/lib/lagrange/engine/roles/model.ex`:

| Measure | Value |
|---|---|
| Lines | 850 |
| `def` heads / `defp` heads | 10 / 60 |
| Session block (`preset_session` to `fresh`) | lines 416-535, about 120 lines, 2 Ash reads (`claimed?/2` at :434, `sent_back_from/1` at :485) |
| `WebFetch` block (`web_fetch` to `withheld`) | lines 762-830, about 70 lines |
| `@doc false` functions called from another module | 2: `resumable_session/1` (:455), `sent_back_from/1` (:485) |
| Calls from `roles/prompt_sections.ex` | 5: :211, :212, :235, :236, :237 |
| Calls inside `model.ex` | `resumable_session` at :187, `preset_session` at :188, `continues_plan?`/`sent_back_from`/`resume_refused?`/`fresh` at :139-140, `web_fetch` at :192 |

Engine modules by size: `flow/runner.ex` 1,469, `pipeline.ex` 880,
`roles/model.ex` 850.

Tests in `packages/lagrange_engine/test/` that drive the session block:
`lagrange/engine/roles/resume_role_session_test.exs` (178 lines, 6 tests:
resume, rewritten task, refused resume starts fresh, sent back, another
role never resumed, option not declared),
`lagrange/engine/roles/prompt_delta_test.exs`,
`lagrange/engine/stage_continuation_count_test.exs` and
`promoted/group_role_options_by_concern/grouped_options_test.exs`
(`continues_plan`). The `WebFetch` block is driven only from model
access (`packages/lagrange_model_access/test/lagrange/model_access/engine_harness_test.exs`
and `packages/lagrange_model_access/test/lagrange/model_access/api/platform_server_name_test.exs`);
no test asserts the `:tool_withheld` event, so task 1.1 adds one first.

## Decisions

### D1. The target interface

```elixir
defmodule Lagrange.Engine.Roles.Model.Session do
  @moduledoc tier: :internal
  @spec preset(Context.t(), atom()) :: String.t() | nil
  @spec resumable(Context.t() | term()) :: String.t() | nil
  @spec sent_back_from(Context.t() | term()) :: Lagrange.Engine.Stage.t() | nil
  @spec continues_plan?(Context.t() | term()) :: boolean()
  @spec resume_refused?(term()) :: boolean()
  @spec fresh(Context.t()) :: Context.t()
end

defmodule Lagrange.Engine.Roles.Model.WebFetch do
  @moduledoc tier: :internal
  @spec apply(keyword(), Context.t(), map()) :: keyword()
end
```

Each function is today's private or `@doc false` function moved verbatim,
renamed only where the module name now says it (`preset_session` to
`preset`, `resumable_session` to `resumable`, `web_fetch` to `apply`).
`Profiles` names no type for a resolved profile, so `apply/3` takes the
`map()` its caller passes today.

### D2. Callers

`Roles.PromptSections` calls `Session.resumable/1`,
`Session.sent_back_from/1` and `Session.continues_plan?/1`.
`Roles.Model` calls `Session` and `WebFetch`. `Roles.Model` keeps
`resumable_session/1`, `sent_back_from/1` and `continues_plan?/1` as
`defdelegate`s with `@doc false` for one release; a later change removes
them once `git grep` finds no caller outside the engine.

### D3. No compile-time edge back

`Session` and `WebFetch` name `Roles.Context`, `Stage`, `Pipelines`,
`StageProducts`, `StageTools`, `Subjects` and `Harness` as `Roles.Model`
does today, and never `Roles.Model`, so the call module depends on its
rules and not the reverse.

## Reuse record

- `split-the-runner-by-responsibility` and
  `keep-the-flow-runner-to-its-step-walk`: the same move-whole pattern.
- Rejected: a `Session` struct over the four context fields the rules
  read. The rules read `Roles.Context` as they do now; a struct would be
  a second copy.

## Risks / Trade-offs

- `defdelegate`s keep two names for one rule for a release. Accepted, so
  no caller outside the engine breaks without a notice.
- The `WebFetch` rule emits a run event; moved code keeps its `rescue`,
  so a failed emit still only logs.
