## 1. Lagrange

- [ ] 1.1 Override `handle_missing_translation/5` and `handle_missing_plural_translation/7` in every Lagrange Gettext backend to ask the `locales:` backends with a package-prefixed domain (design D1); verify `platform/FR-210/S1`, `S2` and `S3`; oracle: a fallback that tries only the first listed backend passes S1 but not a two-package setup.
- [ ] 1.2 Add the engine's Gettext backend and `prompt` domain, and render `reader.progress`'s example lists from it (design D4); verify `engine/FR-590/S1` and `S2`; oracle: leaving the msgid in place of an empty list fails S2.
- [ ] 1.3 Add the locale check task to gatehouse (design D3); verify `platform/FR-211/S1` and `S2`; oracle: comparing against the current tree instead of the dependency's templates passes S2.
  SCR-001: the task runs in each product's gate against the `.pot` templates of the Lagrange packages in that product's deps (design D3); S1 and S2 read for the product's catalogues.

- [ ] 1.4 Offer only served languages in `LagrangeWeb.LocaleHook` and label them through D1's fallback (design D6); verify `platform/FR-210/S4` and `S5` in `packages/lagrange_web_kit/test/lagrange_web/locale_package_test.exs` with a fixture locale backend and no `ru` catalogue in the kernel; oracle: keeping `Locale.values/0` in the picker fails S5, and a label read from the kernel's own backend only renders "Russian" and fails S4. {tier: standard}
  SCR-001: the fixture locale backend stands for a product's own backend, and the test lives at `packages/lagrange_web_kit/test/lagrange_web/product_locale_test.exs` (`proposed/contract.yaml`); S1 and S4 read "the product's own catalogues".

## 2. The locale package (superseded by SCR-001)

- [ ] 2.1 {person: person/001-create-the-lagrange-locale-ru-repository.md} Create the `lagrange_locale_ru` repository from the current `ru` catalogues of web kit, kernel, billing and hosting and the Russian examples of `reader.progress.md`; run the locale check. {tier: standard}
  Deferred until 1.1 to 1.3 land: it is a new repository a person creates.
  Recommended: create the lagrange_locale_ru repository now, from the current catalogues, before task 3.1 deletes them here.
  Superseded by SCR-001 ("in each product", owner, 2026-11-05): no `lagrange_locale_ru` repository is created, and this is no Lagrange task. Each product copies the catalogues itself; see "Handoff to the products". A person may delete this line.
- [ ] 2.2 {person: person/002-add-the-dependency-and-locales-to.md} Add the dependency and `locales:` to RESHER, Axonn and Reelsberry.
  Deferred: product repositories.
  Recommended: add the dependency in each product once 2.1's repository has a tagged release.
  Superseded by SCR-001: product work, listed per product under "Handoff to the products". A person may delete this line.

## 3. Leave

- [ ] 3.1 Delete `packages/*/priv/gettext/ru/**` and the Russian example phrases from `packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md`; a person drops their two `text: [allow:]` entries from `.gatehouse.exs`; `mix gatehouse.step text` passes.
  SCR-001: no new `text: [allow:]` entry is needed afterwards (no locale package in this repository). The person's `.gatehouse.exs` patch, in the same commit as the deletion, removes exactly these lines from `text: [allow:]`:
      {"packages/*/priv/gettext/ru/LC_MESSAGES/*.po",
       "Russian translations; move out by ship-russian-translations-as-a-locale-package"},
      {"packages/lagrange_engine/lib/lagrange/engine/prompt/shipped/reader.progress.md",
       "Russian example phrases; move into translation data by ship-russian-translations-as-a-locale-package"},
  Before deleting, wait until each product's handoff below is done (design D5, step 3).

## Handoff to the products

Not Lagrange tasks (SCR-001): each runs in the product's own repository,
after tasks 1.1 to 1.4 land and before task 3.1.

- RESHER: copy `packages/{lagrange_web_kit,lagrange_kernel,lagrange_billing,lagrange_hosting}/priv/gettext/ru/LC_MESSAGES/*.po` from Lagrange at the commit before task 3.1 into `priv/gettext/ru/LC_MESSAGES/<lagrange package>/<domain>.po` (design D2), add the Russian `reader.progress` examples as `prompt`-domain translations, list the product's backend under `config :lagrange_web_kit, locales:`, and add the locale check of task 1.3 to its gate; verify with its own suite that a `ru` person reads Russian mail and screens.
- Axonn: the same.
- Reelsberry: the same.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate ship-russian-translations-as-a-locale-package --strict`.
