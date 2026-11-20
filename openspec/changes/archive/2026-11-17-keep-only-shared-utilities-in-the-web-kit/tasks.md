## 1. Preconditions

- [ ] 1.1 Wait for Axonn's `take-the-studio-shell-into-axonn` to land on Axonn's `main`, still on the old pin (design D3); verify Axonn's task 4.1 check: no file in its `apps/` names a module its `manifest.tsv` marks `move`.
- [x] 1.2 Delete `openspec/changes/let-the-product-word-the-shell` and remove `FR-413`, `FR-414`, `FR-415`, `FR-418` from `drop-the-axonn-defaults-from-the-shell`'s delta and tasks, keeping its engine, header, event and serving-path parts; verify `openspec validate drop-the-axonn-defaults-from-the-shell --strict` and `mix openspec.check`.

## 2. Delete the visual modules

- [x] 2.1 Delete the modules design.md lists as "draws or words" and the registry, with their tests, by one script over the list (design D1); verify `mix compile --warnings-as-errors` in `packages/lagrange_web_kit` and its suite.
- [x] 2.2 Drop `use LagrangeWeb.Shell.UI` and the shell's `CoreComponents` from `LagrangeWeb.html_helpers/0`, since the components they import are deleted in 2.1, move the `.Draft` colocated hook out of `Shell.Layout` into `Shell.Draft`, whose `field/2` names it, and delete `web-shell/FR-442` with its tests, which fail at Axonn's pin too (Axonn skipped its copies); verify the kit compiles with `--warnings-as-errors`.
- [x] 2.3 ~~Split `Plan`~~: `Plan` goes whole, its fold has no caller left (design, Context); verify the kit compiles without it.
- [x] 2.4 Delete the `studio` and `vocabulary` domains and trim `default` with `msggrep --location` (design D6); verify `mix gettext.extract --check-up-to-date` in the kit.
- [x] 2.5 Remove the moved components' entries from `packages/lagrange_web_kit/assets/js`; verify the kit's `assets` build and its JS tests pass.

## 3. Rename the utilities

- [x] 3.1 Rename `Shell.Router`, `Shell.Hooks`, `Shell.Live.RunFeed` and the parsers out of `shell/` with `git mv` and one `sed` map (design D4); verify the kit compiles and its suite passes.
- [x] 3.2 Add the rename step to `Lagrange.Product.Upgrade` and the old names to `Ops.Gates.SourceRules.OldNames`; verify `web-shell/FR-445/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/product/upgrade_web_kit_names_test.exs`; oracle: a step that rewrites only `alias` lines fails S1 on the qualified call.

## 4. The gate

- [x] 4.1 Add `Ops.Gates.SourceRules.WebKitDrawsNothing` with its allowlist rows and list it in `.gatehouse.exs` (design D5); verify `web-shell/FR-444/S1`..`S3` in `ops/test/gates/web_kit_draws_nothing_test.exs`; oracle: a rule that matches `~H` but not `dgettext(` fails S2.
- [x] 4.2 Add the kit's CHANGELOG entry naming the removed modules, the renames and the upgrade; run `mix precommit` and `openspec validate keep-only-shared-utilities-in-the-web-kit --strict`.
