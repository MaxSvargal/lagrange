## Context

Axonn's `design.lint.ex` holds `:bespoke_date` (pattern `Calendar\.strftime\(`, every `.ex` and `.heex` under the web app's `lib`) and `--kit`, which reads `@kit_files` by regex and prints each module, its `def x(assigns)` and the first line of its moduledoc.

## Decisions

**The rule lives in gatehouse, beside the other shipped rules.** A product turns it on by listing it under `source_rules: [modules:]` and naming `:source_rules` in `gates:`, as for `AshWay`. Shipping it from `lagrange_web_kit` through `:gatehouse_source_rules` would reach only `preset: :product` projects, and neither product uses the preset; it would also give the web kit a gatehouse dependency outside test. The message names `LagrangeWeb.Format`, a module, not a product.

**The rule scans code, not prose.** `code/1` blanks the leading moduledoc and comment lines, so a doc that names the call is no finding. Default globs: each `*_web` app's `lib/` in an umbrella, else `lib/*_web/`; `source_rules: [bespoke_date: [sources:]]` overrides them, as `form_recovery` does.

**The kit is parsed, not compiled.** `Code.string_to_quoted/1` gives the first `defmodule`, its top-level `def name(assigns)` clauses and its `@moduledoc`. The purpose is its first paragraph, whitespace folded. A module with no function component is skipped, and so is one whose `@moduledoc` is `false`: both are helpers, not kit parts. Measured against Axonn's kit on 2026-11-18: 30 modules listed, and the one hidden helper (`AxonnWeb.Shell.UI.Helpers`) became a finding until the `false` rule.

**The check is a `Gatehouse.Check`, not a source rule.** A source rule matches lines; this needs the parsed module, and a step is `{:kit, Gatehouse.Kit}` in `gates:`.

**The skill speaks in roles.** Token names are each product's own. The skill sends the reader to `mix gatehouse.kit` and to `mix usage_rules.docs` on the product's type and spacing modules, whose moduledocs carry the tables.

## Measurements

MEASURED 2026-11-18 on the developer Mac: the rule over Reelsberry's tree reports exactly its four files (previz_step.ex line 353, settings_modal.ex line 500, uploads_live.ex line 209, video_models_live.ex line 86) and over Axonn's none.
