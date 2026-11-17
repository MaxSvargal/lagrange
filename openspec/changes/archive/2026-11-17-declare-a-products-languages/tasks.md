## 1. The declaration

- [x] 1.1 Add the `locales` section and `locale` entity (`name`, `english`) to `Lagrange.Product.Dsl`, `Lagrange.Product.Info.locales/1`, and extend the `unique` and `platform_owned` verifiers to refuse a duplicate language and a declared `:en` (design D1); verify `platform/FR-035/S6` in `test/lagrange/product/locales_test.exs`; oracle: a verifier that checks duplicates but not `:en` fails the `:en` case.
- [x] 1.2 Add `Lagrange.Config.locales/0` and `Lagrange.Config.locale_name/2` (design D3); verify with a unit test over a fixture product declaring `ru` and `zh`.

## 2. The type and its readers

- [x] 2.1 Make `Lagrange.Accounts.Locale` a run-time `Ash.Type` with storage `:string`, values `[:en | declared]`, `cast_stored/2` mapping an undeclared value to `:en` and logging it once, and `label/1` from the declaration (design D2); update `test/lagrange/accounts/locale_test.exs`, which asserts the set exactly, to assert it equals the fixture product's declaration; verify `accounts/FR-010/S5` and `S6` in `test/lagrange/accounts/declared_locale_test.exs`; oracle: a `cast_stored/2` that returns `{:error, _}` for `ru` fails S6.
- [x] 2.2 Read the English name through `Lagrange.Config.locale_name/2` in `OutputContract.language_name/1` (design D3); verify `packages/lagrange_engine/test/lagrange/engine/waiting_prompt_test.exs` still passes and a new case for a declared `zh` asks for "Chinese"; `DomainGraphBaselineTest` unchanged.
- [x] 2.3 Resolve the header and the picker at run time in `LagrangeWeb.Plugs.Locale` and `LagrangeWeb.Live.LocaleHook` (design D4); verify `zh-CN` resolves to `zh` for a product declaring `zh` and to `en` for one that does not.
- [x] 2.4 Delete `packages/lagrange_kernel/priv/gettext/language.pot` and every `language.po` (design D5); verify `mix gettext.extract --check-up-to-date` in the kernel and `mix gatehouse.step text` pass.

## 3. Products

- [x] 3.1 Add a `Lagrange.Product.Upgrade` step that writes `locales do locale :ru, name: ..., english: "Russian" end` (the name read from the kernel's `locales` catalogue) into a product module whose web app's `priv/gettext` has a `ru` directory, and a CHANGELOG entry in `lagrange_kernel`; verify with the upgrade test fixture that the step is idempotent (run twice, one section).
- [x] 3.2 Add the kernel `mail` catalogues for `de`, `es`, `ja`, `id`, `hi`; verify every msgstr is filled and `msgfmt --check-format` passes.
- [x] 3.3 Run `mix precommit` and `openspec validate declare-a-products-languages --strict`.
