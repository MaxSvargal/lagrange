## 1. Refusals with no visible input

- [x] 1.1 Write a test first in `packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs`: a plan cap published for a plan whose version another publish took first is refused on `plan`, and `#cap-error` names the refusal. It is red because `form_error/1` drops every refusal that names a field. Then make `Format.form_error/1` keep the refusals on fields the form shows no input for: read them from the form's own fields if the form can tell, else take the dialog's visible fields as a second argument and pass them from each caller. Verify `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/model_tier_live_test.exs`. {tokens: 35000}
  Verify: `cd packages/lagrange_admin_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_admin_web/live/model_tier_live_test.exs` 6 of 6; the whole package 202 of 202. The form cannot tell a hidden input from a visible one, so `form_error/2` takes the dialog's shown fields, and each of the six calls passes them (with `:reason`, the audit's refusal the note input already shows, where the note is the reason); `form_error/1` returns every refusal. `test/promoted/route_and_experiment/experiment_page_test.exs` now expects the experiment dialog's routes refusal in `#define-error`, which it showed nowhere before.
  Fault-injection: packages/lagrange_admin_kit/lib/lagrange_admin_web/format.ex -- form_error/2 rejects every error naming a field (`&Map.get(&1, :field)` in place of `&(Map.get(&1, :field) in shown)`)
  Caught-by: packages/lagrange_admin_kit/test/lagrange_admin_web/live/model_tier_live_test.exs:121 -- "a cap whose version another publish took first is refused on its plan in the error line"

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit show-a-refusal-with-no-visible-input-in-the-dialog-line --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
  Verify: `mix gatehouse.openspec.task_commit show-a-refusal-with-no-visible-input-in-the-dialog-line --ticked` exited 0.
