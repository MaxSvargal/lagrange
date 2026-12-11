## 1. The judge sees the person

- [x] 1.1 Add the optional `judge_password/3` and `password_set/2` callbacks (D1, D2) and call `password_set/2` after the hash is written on registration, change and reset; verify `accounts/FR-069/S1`, `S2` and `S3` in `packages/lagrange_kernel/test/lagrange/accounts/password_history_test.exs`; oracle: with `password_set/2` called after the transaction commits, S2's refusing authority leaves the new password set and S2 fails.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/user/changes/password_set.ex -- the `:error` answer of `password_set/2` releases the holds and keeps the write
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/password_history_test.exs:87 -- "a failed notice rolls the reset back"

## 2. Password sign-in

- [x] 2.1 Add `password_held_at` to `Membership` with its migration, judge the entered password on `:sign_in_with_password`, set the hold on an explicit refusal and clear every hold on a successful set (D4); make `Binding` answer `:password_change_required` for a held membership; verify `accounts/FR-070/S1`, `S2` and `S3` in `packages/lagrange_kernel/test/lagrange/accounts/sign_in_judge_test.exs`; oracle: with the hold cleared only for the organization that refused, S1's second organization stays held after the new password and S1 fails.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/user/changes/password_set.ex -- an accepted set returns without `release_holds/1`, so no hold ends
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/sign_in_judge_test.exs:83 -- "a rule tightened after the password was set sends the person to set a new one"

## 3. Registration from an invitation

- [x] 3.1 Add the optional `invitation_id` argument to `:register_with_password` and put `JudgePassword` on it for a pending invitation to the same address (D5); verify `accounts/FR-071/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/invitation_registration_judge_test.exs`; oracle: a judge that skips a `nil` user passes S2 and fails S1.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/user/changes/judge_password.ex -- `refusal/3` answers `nil` for a `nil` person
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/invitation_registration_judge_test.exs:65 -- "a password the inviting organization refuses creates no account"
- [x] 3.2 Pass the invitation from the return path in the web kit's registration form; verify a web-kit test that opens an invitation link signed out, registers with a refused password and sees the authority's message on the password field; oracle: a form that drops the return path registers the account and the test fails.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/identity_form.ex -- `invitation_id/2` never matches the invitation path, so the form drops it
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/invitation_registration_test.exs:46 -- "a registration from an invitation link is judged by the inviting organization"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate keep-a-members-password-history-and-age --strict`. {no-behavior: gate runs; no logic}
  Verify: `openspec validate keep-a-members-password-history-and-age --strict` is valid; `mix precommit` and `mix openspec.check` run on the lane head lg151-1211 before hand-back.
