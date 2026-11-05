## Why

The owner decided on 2026-11-05 that Lagrange holds no Russian text, not
even translations (`keep-repository-text-in-english`). Lagrange ships
Russian catalogues today: `lagrange_web_kit`'s `default`, `errors`,
`studio` and `vocabulary`, and the `mail` and `language` catalogues of
`lagrange_kernel`, `lagrange_billing` and `lagrange_hosting`. The engine's
shipped `reader.progress` prompt carries Russian example phrases. Three
products serve Russian-speaking people (RESHER, Axonn, Reelsberry), and
each would lose its Russian screens and mail if the catalogues were simply
deleted. Until this change lands, those files stay under temporary
`text: [allow:]` entries naming it.

## What Changes

- **A locale package.** `lagrange_locale_ru`, in its own repository, holds
  the Russian catalogues of every Lagrange package, one directory per
  package, and the Russian example phrases of shipped prompts. A product
  depends on it and lists its backend under `config :lagrange_web_kit,
  locales:`.
- **Lagrange's backends fall back to the locale package.** Each Lagrange
  Gettext backend overrides `handle_missing_translation/5` and
  `handle_missing_plural_translation/7` to ask the listed locale backends,
  then falls back to the English msgid. No call site changes.
- **Lagrange keeps only `.pot` templates.** The `ru` catalogues leave the
  repository, with their two `text: [allow:]` entries. The existing
  `gettext` gate step keeps the templates current.
- **The locale package is checked against Lagrange's templates.** It
  declares the Lagrange range it translates; its check merges against
  that version's `.pot` files, reports untranslated msgids and fails on
  obsolete ones.
- **Prompt examples become translation data.** The shipped
  `reader.progress` template keeps its English examples; examples in other
  languages render from the engine's `prompt` domain, translated by the
  listed locale backends.

## Non-Goals

- Other languages than Russian: the mechanism takes any, the package is
  per language.
- Moving the chat studio's own Russian: it leaves with its code
  (`split-the-core-from-the-agent-studio`, D6a).
- A runtime catalogue loader: catalogues stay compiled, in the locale
  package.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-210` and `platform/FR-211`.
- `engine`: adds `engine/FR-590`.

## Impact

- `packages/lagrange_web_kit`, `lagrange_kernel`, `lagrange_billing`,
  `lagrange_hosting`: the fallback in each backend; `priv/gettext/ru/**`
  removed. `LagrangeWeb.LocaleHook` offers only served languages, each
  named in itself from the locale package (design D6).
- `packages/lagrange_engine`: a Gettext backend with the `prompt` domain;
  `reader.progress.md` renders the example lists.
- `packages/gatehouse`: the locale check task, run in the locale package.
- `.gatehouse.exs`: the two `text: [allow:]` entries this change names go.
- A new repository, `lagrange_locale_ru`.

## Consumers

- RESHER (its `mix.exs` depends on Lagrange by path; it serves Russian).
  Cost: one dependency and one config line. Escape hatch: pin the last
  Lagrange version that ships the `ru` catalogues.
- Axonn, Reelsberry. Cost and escape hatch the same.
