## 1. Delete

- [x] 1.1 Delete the web kit's record screen. `LagrangeWeb.Screen` goes with its modules, `lagrange_screens/1` with `LagrangeWeb.Shell.Router.Screens`, `SideNav.screen_nav/1`, `LagrangeWeb.Format.decimal/2` (design D3), the DSL document, the `cheat_sheets` alias, the `backpex` and `ash_backpex` dependencies and the `:backpex` test config of `packages/lagrange_web_kit` (D2), with the screen tests, fixtures and migration, the screen endpoint in `test/test_helper.exs`, the gettext entries only `screen/action.ex` wrote, the `api.snapshot` and `surface.baseline` lines, and the `ops/seams.exs` entry. Drop `lagrange_screens/1` and the `/catalog` assertion from `test/lagrange_web/shell/content_security_policy_test.exs` (D4). Verify `git grep "LagrangeWeb.Screen\|lagrange_screens\|screen_nav"` finds no code, and the web kit's tests pass. {no-behavior: deletion of code no product calls; the remaining tests grade what stays}
- [x] 1.2 Delete the `:screen` kind from `LagrangeWeb.Surface.Test` and `LagrangeWeb.Surface.Test.Screen` in `packages/lagrange_test_kit_web`, with its fixture (router, endpoint, crates, stock, migration), its config, its suite and test, and the `lagrange_web_kit` test dependency (D5); drop the kind from `docs/agents/testing.md`. Verify the test kit's tests pass. {no-behavior: deletion of a surface kind no product registers}

## 2. Close the draft

- [x] 2.1 Close the screen draft. Delete `openspec/changes/draw-every-record-page-as-a-screen`, superseded by this change, and drop it from `give-the-owner-every-record-it-manages` (its `depends_on`, proposal, design and task 1.1), `put-the-outbox-on-oban`, `docs/harvest/kit-vs-bare.md`, `fit-every-package-under-its-complexity-ceiling` task 18.1, `send-a-content-security-policy-from-the-shell` (`FR-434/S2`) and `split-the-core-from-the-agent-studio`. Verify `git grep draw-every-record-page-as-a-screen` names only this change and records of done tasks. {no-behavior: change documents}

## 3. Gates

- [ ] 3.1 Run the gates. Run `mix precommit`, `mix openspec.check` and `openspec validate remove-the-record-screen --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
