## Why

Axonn holds its UI method in `docs/agents/ui.md` and its kit catalogue in hand-written tables beside `mix design.lint --kit` (`apps/axonn_web/dev/mix_tasks/design.lint.ex`). Reelsberry, the second product, has neither: its agents draw pages without a method, and four of its studio files format dates by hand with `Calendar.strftime(` (`apps/reelsberry_web/lib/reelsberry_web/studio/{previz_step,settings_modal,uploads_live,video_models_live}.ex`), the rule Axonn's lint holds as `:bespoke_date`, while the one way to print a date is `packages/lagrange_web_kit/lib/lagrange_web/format.ex:14`. A table about a kit drifts from the kit; the source already says what each module draws.

## What Changes

- `Gatehouse.SourceRules.BespokeDate`: `Calendar.strftime(` in a product's `*_web` `lib/` is a finding naming `LagrangeWeb.Format.date/1` and `moment/1` (`verification/FR-1339`).
- `mix gatehouse.kit`: the catalogue of the modules `kit: [paths:]` names, read from source without compiling: each module, its function components as `<.name>`, and the first paragraph of its `@moduledoc` (`verification/FR-1340`).
- `Gatehouse.Kit` as a `Gatehouse.Check`: a kit module with function components and no stated purpose is a finding (`verification/FR-1341`).
- `lagrange_web_kit` ships a `ui-method` skill under `usage-rules/skills/`, the product-agnostic part of Axonn's `docs/agents/ui.md` written in roles (`platform/FR-276`).

## Non-Goals

- A per-module moduledoc mode for `mix gatehouse.kit`: `mix usage_rules.docs Some.Module` already prints one.
- Editing Axonn or Reelsberry. Each adopts at its next pin.
- Axonn's other design-lint rules; they name Axonn tokens.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1339`, `FR-1340` and `FR-1341`.
- `platform`: adds `platform/FR-276`.

## Impact

- `packages/gatehouse`: two modules, one task, the `kit:` config key.
- `packages/lagrange_web_kit`: the skill, `usage-rules` in the package files, one usage-rules line.

## Consumers

- Reelsberry: lists the rule module (`packages/gatehouse/lib/gatehouse/source_rules/bespoke_date.ex`) and `:source_rules`, fixes its four hits, sets `kit:` and syncs the skill from `packages/lagrange_web_kit/usage-rules/skills/ui-method/SKILL.md`.
- Axonn: replaces `--kit` and `:bespoke_date` with these and cuts `docs/agents/ui.md` to its token names.

Cost: two small modules, a task and a skill file.
Escape hatch: a product that sets none of the keys sees no change.
