## 1. Products first

- [x] 1.1 Give Reelsberry its own organization, invitation and export pages in its own locale (English); verify its router tests and `apps/reelsberry_web` suite. {no-behavior: the work and its tests are in the product repository}

## 2. The kit

- [x] 2.1 Add `LagrangeWeb.SessionBinding` and `Lagrange.Accounts.Invitation.state/1`; verify `web-shell/FR-446/S1`..`S3`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/session_binding.ex -- `enter/3` ignores the stored `:return_to`
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/session_binding_test.exs -- "a member enters, the binding is announced, and the stored path is taken"
- [x] 2.2 Delete the three controllers, their HTML modules and templates and the `:organizations` and `:invitations` groups, move the refusal flash into `BindOrganization`, and route the kit's binding tests through a test picker (D2, D3); verify `web-shell/FR-410/S1`, the kit's suite and `mix gettext.extract --check-up-to-date`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/plugs/bind_organization.ex -- the unbinding puts no refusal flash
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/sign_in_closure_test.exs -- "closing ends a bound session"
- [x] 2.3 Amend `settle-the-identity-surfaces` and `headless-platform-routes`, update the README, CHANGELOG, usage rules and `api.snapshot`; verify `mix openspec.check` and `mix precommit`. {no-behavior: documentation and spec text}

## 3. Pins

- [x] 3.1 Bump Axonn's and Reelsberry's Lagrange pins, call `SessionBinding` from their pages and drop `except:`; verify each product compiles with `--warnings-as-errors` and its organization, invitation and export tests pass. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
