## Why

Five admin dialogs submit to an Ash create action through a plain `to_form(params, as: ...)` and turn a refusal into one line of text above the buttons:

- image models: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/image_model_live.ex:93-101`, shown in `#publish-error` (line 202);
- tier bindings: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/model_tier_live.ex:79` and `:107`, in `#bind-error`;
- plan caps: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/plan_cap_live.ex:67` and `:95`, in `#cap-error`;
- experiments: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/experiment_live.ex:52-75`, in `#define-error`;
- golden sets and replays: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/replay_live.ex:54-106`, in `#golden-error`.

The actions behind them are code interfaces (`packages/lagrange_model_access/lib/lagrange/model_access/model_access.ex:115-127`, `packages/lagrange_engine/lib/lagrange/engine/engine.ex:143-182`). The form is rebuilt from the raw params after a refusal and carries no errors. An operator who enters a zero markup reads "markup must be greater than 0" in a line beside the buttons, finds the field by name, and gets no mark on the field itself. `CoreComponents.input` already shows a field's errors (`packages/lagrange_admin_kit/lib/lagrange_admin_web/components/core_components.ex:140-145`); these forms never give it any.

The owner decided on 2026-11-28 that a refused field is marked under the field itself, not in one line above the form.

## What Changes

- Each of the five dialogs builds an `AshPhoenix.Form` for its action, with the actor. The page's params shaping (sizes without blanks, `enabled` from a string, the author from the actor, the golden set's items from JSON) moves into the form's `transform_params`.
- `change` validates through the form, and `publish` submits through it. A refusal on a field shows under that field. A refusal with no field stays in the dialog's error line.

## Non-Goals

- `LagrangeAdminWeb.AgentProfileLive`'s tools and layer forms, which build a settings map rather than a resource's attributes.
- `LagrangeAdminWeb.EnrollLive`, which keeps a TOTP secret in the process and maps errors onto the enrolment token.
- The dialogs' markup and ids.

## Impact

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/`: `image_model_live.ex`, `model_tier_live.ex`, `plan_cap_live.ex`, `experiment_live.ex`, `replay_live.ex`.
- Their tests: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/image_model_live_test.exs`, `model_tier_live_test.exs`, `packages/lagrange_admin_kit/test/promoted/route_and_experiment/experiment_page_test.exs`, `replay_page_test.exs`.

## Consumers

- RESHER: its operators edit models, tiers, caps and experiments in the admin mounted through `config/config.exs`; a refused field is now marked where it is.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same dialogs, the same change.
  Cost: none.
  Escape hatch: none needed.
