## Why

`Lagrange.Engine.Roles.Model` is "the one place a role talks to a model"
(`packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:2-4`), and at
850 lines (MEASURED 2026-11-24) it is the engine's third largest module.
Two of its blocks are rules other modules need without the call:

- **Which session a launch resumes.** `preset_session`, `claimed?`,
  `resumable_session/1`, `own_session`, `sent_back_from/1`,
  `continues_plan?/1`, `resume_refused?` and `fresh`
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:416-535`,
  about 120 lines, two of them Ash reads). `Roles.PromptSections` decides
  what a resumed prompt carries by calling three of them on `Roles.Model`
  (`packages/lagrange_engine/lib/lagrange/engine/roles/prompt_sections.ex:211-212`,
  `packages/lagrange_engine/lib/lagrange/engine/roles/prompt_sections.ex:235-237`),
  two of which are `@doc false`
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:454`,
  `packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:483`). The
  moduledoc of `resumable_session/1` says it is "one function, read by the
  launch and by `PromptSections.build/3`, so the two cannot disagree": a
  shared rule kept as a hidden function of the call module.
- **Whether a launch holds `WebFetch`.** `web_fetch`, `fetching`,
  `with_fetch_turns`, `with_web_fetch`, `without_web_fetch` and `withheld`
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:762-830`,
  about 70 lines) rewrite the launch options and emit `:tool_withheld`;
  no test in the engine drives them.

The rest of the module is the call itself: resolve the profile, launch,
meter, record the account and stamp the transcript.

## What Changes

- **`Lagrange.Engine.Roles.Model.Session` states the session rules** as
  public functions with `@doc`: `preset/2`, `resumable/1`,
  `sent_back_from/1`, `continues_plan?/1`, `resume_refused?/1` and
  `fresh/1`. `Roles.Model` and `Roles.PromptSections` both call it.
- **`Lagrange.Engine.Roles.Model.WebFetch` holds the `WebFetch` rule** as
  `apply/3` over the launch options, emitting `:tool_withheld` as today.
- **`Roles.Model` keeps the call**, and keeps `resumable_session/1`,
  `sent_back_from/1` and `continues_plan?/1` as `defdelegate`s for one
  release so nothing outside the engine breaks.

## Non-Goals

- No behaviour change: same launch options, same `--session-id` and
  `--resume` values, same prompt sections, same run events.
- The harness-account hand-off through the process dictionary
  (`Roles.Model.HarnessAccount`); it is a deliberate, documented choice.
- `Roles.Model.Prose`, `ReplySummary` and the other absorbers, which
  `read-every-harness-key-through-the-wire` changes.
- New options, a session struct or a behaviour.

## Metric

- `roles/model.ex` lines: 850 today; target 680 or fewer.
- `@doc false` functions of `Roles.Model` called from another module:
  2 today; target 0.

## Impact

- `packages/lagrange_engine`: `roles/model.ex`, `roles/prompt_sections.ex`,
  two new files under `lib/lagrange/engine/roles/model/`, `tier: :internal`;
  one characterization test file for the `WebFetch` rule.
- `packages/lagrange_engine/api.snapshot`: `Roles.Model` is `tier: :public`;
  its public functions stay, so the snapshot is unchanged.
- No other package changes. Touches `roles/model.ex`, as does
  `read-every-harness-key-through-the-wire` (one line, `at_ceiling?/1`);
  either can land first.
