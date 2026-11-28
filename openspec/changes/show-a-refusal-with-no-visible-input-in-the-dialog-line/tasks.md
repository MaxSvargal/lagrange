## 1. Refusals with no visible input

- [ ] 1.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs`: a plan cap published for a plan whose version another publish took first is refused on `plan`, and `#cap-error` names the refusal. It is red because `form_error/1` drops every refusal that names a field. Then make `Format.form_error/1` keep the refusals on fields the form shows no input for: read them from the form's own fields if the form can tell, else take the dialog's visible fields as a second argument and pass them from each caller. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/model_tier_live_test.exs`. {tokens: 35000}

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit show-a-refusal-with-no-visible-input-in-the-dialog-line --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
