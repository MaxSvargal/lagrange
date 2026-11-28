## 1. Errors under their fields

- [x] 1.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/image_model_live_test.exs`: an edit submitted with markup `0` shows its message beside the `image_model[markup]` input, and the other prices keep the values entered. It is red because the refused form is rebuilt from the params with no errors. Then build the image model dialog on `AshPhoenix.Form.for_create(ImageModel, :publish, actor: ..., transform_params: ...)`, validate on `change`, submit on `publish`, and keep `#publish-error` for refusals with no field. Update the existing zero-markup case to read the field's message. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/image_model_live_test.exs`. {tokens: 35000}
  Fault-injection: rebuilt the form with `to_form(params, as: :image_model)` after a refusal; the zero-markup case went red, then reverted.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/image_model_live_test.exs`.
- [x] 1.2 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs`: a tier binding submitted with an empty note shows its message beside `tier[note]`, and a plan cap with a run budget of `-1` shows its message beside `cap[run_budget_usd]`. It is red for the same reason. Then move `model_tier_live.ex` and `plan_cap_live.ex` onto `AshPhoenix.Form` the same way, keeping `#bind-error` and `#cap-error` for refusals with no field. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/model_tier_live_test.exs`. {tokens: 35000}
  Fault-injection: rebuilt the cap form with `to_form(params, as: :cap)` after a refusal; the cap half of the case went red (the binding half stayed green), then reverted.
  Deviation: the cap dialog has no `run_budget_usd` input, so the case uses `cap[stage_budget_usd]` with `-1`.
  Caught-by: `packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs`.
- [x] 1.3 Write a test first in `packages/lagrange_admin_kit/test/promoted/route_and_experiment/experiment_page_test.exs`: an experiment defined with no key shows its message beside `experiment[key]`, and in `replay_page_test.exs` a golden set with no name shows its message beside `golden_set[name]`. It is red for the same reason. Then move `experiment_live.ex` and both forms in `replay_live.ex` onto `AshPhoenix.Form`, keeping `#define-error` and `#golden-error` for refusals with no field. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/promoted/route_and_experiment`. {tokens: 40000}
  Fault-injection: rebuilt the experiment form from params after a refusal; the experiment case went red (replay case stayed green), then reverted.
  Caught-by: `packages/lagrange_admin_kit/test/promoted/route_and_experiment/experiment_page_test.exs`.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit edit-admin-records-through-ash-phoenix-forms --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
