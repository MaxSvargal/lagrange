## 1. Lagrange

- [ ] 1.1 Override `handle_missing_translation/5` and `handle_missing_plural_translation/7` in every Lagrange Gettext backend to ask the `locales:` backends with a package-prefixed domain (design D1); verify `platform/FR-210/S1`, `S2` and `S3`; oracle: a fallback that tries only the first listed backend passes S1 but not a two-package setup.
- [ ] 1.2 Add the engine's Gettext backend and `prompt` domain, and render `reader.progress`'s example lists from it (design D4); verify `engine/FR-590/S1` and `S2`; oracle: leaving the msgid in place of an empty list fails S2.
- [ ] 1.3 Add the locale check task to gatehouse (design D3); verify `platform/FR-211/S1` and `S2`; oracle: comparing against the current tree instead of the dependency's templates passes S2.

- [ ] 1.4 Offer only served languages in `LagrangeWeb.LocaleHook` and label them through D1's fallback (design D6); verify `platform/FR-210/S4` and `S5` in `packages/lagrange_web_kit/test/lagrange_web/locale_package_test.exs` with a fixture locale backend and no `ru` catalogue in the kernel; oracle: keeping `Locale.values/0` in the picker fails S5, and a label read from the kernel's own backend only renders "Russian" and fails S4.

## 2. The locale package

- [ ] 2.1 (attended) Create the `lagrange_locale_ru` repository from the current `ru` catalogues of web kit, kernel, billing and hosting and the Russian examples of `reader.progress.md`; run the locale check.
  Deferred until 1.1 to 1.3 land: it is a new repository a person creates.
  Recommended: create the lagrange_locale_ru repository now, from the current catalogues, before task 3.1 deletes them here.
- [ ] 2.2 (attended) Add the dependency and `locales:` to RESHER, Axonn and Reelsberry.
  Deferred: product repositories.
  Recommended: add the dependency in each product once 2.1's repository has a tagged release.

## 3. Leave

- [ ] 3.1 Delete `packages/*/priv/gettext/ru/**` and the Russian example phrases from `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md`; a person drops their two `text: [allow:]` entries from `.gatehouse.exs`; `mix gatehouse.step text` passes.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate ship-russian-translations-as-a-locale-package --strict`.
