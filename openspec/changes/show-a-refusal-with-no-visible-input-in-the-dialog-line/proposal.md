## Why

The admin dialogs built on `AshPhoenix.Form` show a refusal on a field under that field's input, and `LagrangeAdminWeb.Format.form_error/1` puts only the refusals with no field in the dialog's error line (`packages/lagrange_admin_kit/lib/lagrange_admin_web/format.ex:78`). A refusal on a field the dialog has no visible input for is shown nowhere:

- the plan cap dialog sends `plan` through a hidden input (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/plan_cap_live.ex:163`), and the `publish` action keeps one version per plan (`packages/lagrange_model_access/lib/lagrange/model_access/plan_cap.ex:171`). Two operators who publish the same plan's caps at once: the second is refused on `plan`, the dialog stays open, and nothing on it says why;
- the action accepts `run_budget_usd`, `fast_output` and `author_id` (`packages/lagrange_model_access/lib/lagrange/model_access/plan_cap.ex:126-136`), and the dialog has no input for any of them. A validation on one of them refuses silently too.

The operator sees a Publish button that does nothing.

## What Changes

- `Format.form_error/1` also returns the refusals on fields the form has no visible input for, each named by its field, in the dialog's error line. A refusal on a field with a visible input stays under the input, as `edit-admin-records-through-ash-phoenix-forms` set.
- Each dialog that calls `form_error/1` keeps calling it. The five dialogs change only if the function needs their visible fields passed in; task 1.1 decides.

## Non-Goals

- `LagrangeAdminWeb.EnrollLive` and `LagrangeAdminWeb.AgentProfileLive`, which do not build an `AshPhoenix.Form`.
- The dialogs' markup and ids.

## Impact

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/format.ex` and, if it takes the visible fields, its callers in `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/`.
- `packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs`.

## Consumers

- RESHER: its operators publish caps in the admin mounted through `config/config.exs`; a refused publish now says why.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same dialogs, the same change.
  Cost: none.
  Escape hatch: none needed.
