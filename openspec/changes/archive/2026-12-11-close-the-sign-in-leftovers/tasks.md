## 1. Idle page

- [x] 1.1 Write the LiveView test for `accounts/FR-067/S1` and `S2` first in `packages/lagrange_web_kit/test/lagrange_web/live/idle_page_test.exs`, on the session clock the idle tests bind; fix `LagrangeWeb.Live.SessionHook` if it fails; verify both scenarios; oracle: with the `:idle_due` timer never armed, S1 keeps the page open, which the request-path tests of `accounts/FR-062` do not notice.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/live/session_hook.ex -- `schedule/2` never arms the `:idle_due` timer (a deadline sets `nil`)
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/live/idle_page_test.exs:88 -- "a page left open with nothing sent leaves at the deadline"

## 2. Password change

- [x] 2.1 Add the policy of D3 to `:change_password`; verify `accounts/FR-068/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/change_password_actor_test.exs`; oracle: a policy that authorizes any member of the person's organization passes S1 and fails S2.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/user.ex -- the `:change_password` policy authorizes any actor (`authorize_if(always())`)
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/change_password_actor_test.exs:51 -- "someone else is refused and the password stays"
- [x] 2.2 Add the password page under the signed-in settings and point `:password_change_required` at it (D2); verify `web-shell/FR-424/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web/live/password_live_test.exs`; oracle: a refusal that still links the reset mail fails S1, which expects the binding to complete without a new sign-in.
  Verify: `password_live_test.exs` passes on a lane-gate seat (2 of 2); `sign_in_closure_test.exs`'s `accounts/FR-060/S2` now expects `/account/password`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/plugs/bind_organization.ex -- `:password_change_required` unbinds and sends the person to `/organizations` again
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/live/password_live_test.exs:79 -- "an organization asking for a new password gets one in place, then its page"
- [x] 2.3.1 Add an upgrade step that names every product call of `:change_password` whose actor is not the record (`Upgrade.notice_calls/3`); verify the step's test with a fixture product holding one such call; oracle: a step that matches only `Ash.update/3` misses `Ash.Changeset.for_update(..., :change_password, ...)` and the fixture has both.
  Fault-injection: packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex -- the step's call list keeps only `Ash.update`/`Ash.update!`, dropping `Ash.Changeset.for_update/2,3,4`
  Caught-by: packages/lagrange_kernel/test/mix/tasks/change_password_upgrade_test.exs:57 -- "each run of :change_password for another actor gets a notice naming its line"
- [x] 2.3.2 {person: person/002-run-the-upgrade-dry-run-on-the-products.md} After 2.3.1, run the step's dry run on Axonn, Reelsberry and RESHER read-only and record the calls it names. A person's task: the loop host has no GitHub access to Axonn or Reelsberry. {no-behavior: a recorded read-only run; the step is graded by 2.3.1}
  Verify: the scan above, recorded in person/002, exits 0 on each product.

## 3. Isolation and coupling

- [x] 3.1 Seed one `BoundSession` for the isolation kit's actor and remove its exception from `packages/lagrange_kernel/test/support/isolation.ex` (D4); verify the kit's accounts run passes with the per-member policy on and `platform/FR-005`'s derived cases list `BoundSession`; oracle: with the `BoundSession` read policy reduced to `authorize_if always()`, the kit's cross-tenant case fails.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/bound_session.ex -- the `:read`, `:live`, `:end_session` policy reduced to `authorize_if(always())`; the kit then derives no case for `BoundSession`, so its cross-tenant case does not run and the coverage test fails instead
  Caught-by: packages/lagrange_kernel/test/lagrange/promoted/isolation_test.exs:72 -- "every tenant-scoped resource is covered or excepted" (uncovered: `Lagrange.Accounts.BoundSession`)
- [x] 3.2 Cut or record `Lagrange.Accounts.User -> Lagrange.Accounts.Locale` (D5); verify `mix gatehouse.compile_connected` names no `packages/lagrange_kernel` row; oracle: the edge is in the report on `main` (47 > 46, MEASURED 2026-11-05 at ebcf892d). {no-behavior: a coupling report; no logic}
  Verify: `mix gatehouse.compile_connected` exits 0 and lists no `Lagrange.Accounts.User -> Lagrange.Accounts.Locale` edge. Its `packages/lagrange_kernel` row (52 > 44) names only the inbox, integrations and product DSL edges the base added since.

## 4. For a person

- [x] 4.1 {person: person/001-answer-scr-002-scr-002-fr.md} Answer SCR-002 (`scr/002-fr-063-s1-is-graded-in-the-web-kit.md`, written with this change) of the sign-in change and apply it to that change's `contract.yaml`; verify `mix openspec.check` links `accounts/FR-063/S1` to the path the answer names; oracle: none, no behaviour changes. {no-behavior: a person's answer, recorded Done in person/001 on 2026-12-03}
  Verify: person/001 holds the orchestrator's decision and `Done:` line; the archived sign-in contract names `test/lagrange_web/auth/binding_journal_test.exs` for `accounts/FR-063/S1`.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix openspec.check` and `openspec validate close-the-sign-in-leftovers --strict`. {no-behavior: gate runs; no logic}
  Verify: `openspec validate close-the-sign-in-leftovers --strict` is valid; `mix precommit` and `mix openspec.check` run on the lane head lg151-1211 before hand-back.
