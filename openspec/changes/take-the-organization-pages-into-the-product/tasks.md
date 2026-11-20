## 1. Products first

- [x] 1.1 Give Reelsberry its own organization, invitation and export pages in its own locale (English); verify its router tests and `apps/reelsberry_web` suite.

## 2. The kit

- [x] 2.1 Add `LagrangeWeb.SessionBinding` and `Lagrange.Accounts.Invitation.state/1`; verify `web-shell/FR-446/S1`..`S3`.
- [x] 2.2 Delete the three controllers, their HTML modules and templates and the `:organizations` and `:invitations` groups, move the refusal flash into `BindOrganization`, and route the kit's binding tests through a test picker (D2, D3); verify `web-shell/FR-410/S1`, the kit's suite and `mix gettext.extract --check-up-to-date`.
- [x] 2.3 Amend `settle-the-identity-surfaces` and `headless-platform-routes`, update the README, CHANGELOG, usage rules and `api.snapshot`; verify `mix openspec.check` and `mix precommit`.

## 3. Pins

- [ ] 3.1 Bump Axonn's and Reelsberry's Lagrange pins, call `SessionBinding` from their pages and drop `except:`; verify each product compiles with `--warnings-as-errors` and its organization, invitation and export tests pass.
