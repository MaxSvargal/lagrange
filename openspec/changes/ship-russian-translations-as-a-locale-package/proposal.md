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

Where the Russian text goes was decided the same day: "in each product"
(owner, 2026-11-05; SCR-001). The framework ships the `.pot` templates
and no Russian text, and each product carries its own `ru` translations.

## What Changes

- **Each product holds its own translations.** A product's own Gettext
  backend holds its `ru` translations of Lagrange's messages, one
  directory per Lagrange package, and the Russian example phrases of
  shipped prompts. The product lists that backend under
  `config :lagrange_web_kit, locales:`.
- **Lagrange's backends fall back to the listed backends.** Each Lagrange
  Gettext backend overrides `handle_missing_translation/5` and
  `handle_missing_plural_translation/7` to ask the listed locale backends,
  then falls back to the English msgid. No call site changes.
- **Lagrange keeps only `.pot` templates.** The `ru` catalogues leave the
  repository, with their two `text: [allow:]` entries. The existing
  `gettext` gate step keeps the templates current.
- **A product's translations are checked against Lagrange's templates.**
  A gatehouse task, run in the product, merges the product's catalogues
  against the `.pot` files of the Lagrange packages in its deps, reports
  untranslated msgids and fails on obsolete ones.
- **Prompt examples become translation data.** The shipped
  `reader.progress` template keeps its English examples; examples in other
  languages render from the engine's `prompt` domain, translated by the
  listed locale backends.

## Non-Goals

- Other languages than Russian: the mechanism takes any language a
  product's backend translates.
- A shared locale package or repository (SCR-001).
- Moving the chat studio's own Russian: it leaves with its code
  (`split-the-core-from-the-agent-studio`, D6a).
- A runtime catalogue loader: catalogues stay compiled, in each product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-210` and `platform/FR-211`.
- `engine`: adds `engine/FR-590`.

## Impact

- The apps lagrange_web_kit, lagrange_kernel, lagrange_billing and
  lagrange_hosting: the fallback in each backend; `priv/gettext/ru/**`
  removed. `LagrangeWeb.LocaleHook` offers only served languages, each
  named in itself from the listed backend (design D6).
- The app lagrange_engine: a Gettext backend with the `prompt` domain;
  `reader.progress.md` renders the example lists.
- The app gatehouse: the locale check task, run in each product.
- `.gatehouse.exs`: the two `text: [allow:]` entries this change names go.

## Consumers

- RESHER (its `mix.exs` depends on Lagrange by path; it serves Russian).
  Cost: copy the current `ru` catalogues into its own `priv/gettext`, one
  config line, and the locale check in its gate. Escape hatch: pin the
  last Lagrange version that ships the `ru` catalogues.
- Axonn, Reelsberry. Cost and escape hatch the same.
