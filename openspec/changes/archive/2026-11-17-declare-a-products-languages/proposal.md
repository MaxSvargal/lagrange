## Why

The languages a person can read are a closed enum in `lagrange_kernel`
(`en`, `ru`), and each language's name in itself is a translation in the
kernel's own `language` catalogue (`packages/lagrange_kernel/priv/gettext/`). Adding a language (Axonn wants Chinese)
is therefore a framework change and a pin bump, and the kernel carries
Russian text that `keep-repository-text-in-english` says it must not hold.
Which languages a product serves is the product's policy. The product
should declare it, like every other fact the platform serves it by
(`platform/FR-035`).

## What Changes

- **A product declares its languages.** `use Lagrange.Product` gains a
  `locales` section: one `locale` per language beyond English, each with
  its name in itself and in English. English is always served, because
  every msgid is English, and it is the default.
- **`Lagrange.Accounts.Locale` reads the declaration at run time.** Its
  values, labels and default come from the product. The type stays the
  same module and the column stays text. No migration is needed.
- **A stored language the product no longer declares** reads as English,
  is kept on the row, and is logged once, as `platform/FR-035` already
  rules for other declared values.
- **The kernel's `language` catalogues are deleted** (`priv/gettext/*/LC_MESSAGES/language.po`
  and `language.pot`). A language's name now comes from the declaration.
- **The engine names the run's language from the declaration.**
  `OutputContract.language_name/1` returns the declared English name
  instead of a hard-coded `en`/`ru` table.
- **The locale plug and hook resolve against the declaration at run time**
  instead of a table built at compile time.

## Non-Goals

- Translating anything. Each product owns its catalogues; the lookup
  from Lagrange's msgids into a product's catalogues is
  `ship-russian-translations-as-a-locale-package` task 1.1.
- Regional variants (`zh-Hant`, `pt-BR`). A request is matched on its
  primary subtag, as it is today.
- Moving the web kit's screens and words out of Lagrange
  (`keep-only-shared-utilities-in-the-web-kit`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-035` adds the product's languages to what a
  product declares.
- `accounts`: `accounts/FR-010` makes the closed set the product's
  declared set.

## Impact

- `packages/lagrange_kernel`: the `locales` section and `locale` entity in
  `Lagrange.Product.Dsl` and `Lagrange.Product.Info`; `Lagrange.Accounts.Locale`
  becomes a run-time type; `priv/gettext/**/language.po{,t}` deleted.
- `packages/lagrange_resource`: `Lagrange.Config` reads the declared
  languages, the one place a package reads the product.
- `packages/lagrange_engine`: `OutputContract.language_name/1`.
- `packages/lagrange_kernel/priv/gettext/{de,es,ja,id,hi}/LC_MESSAGES/mail.po`:
  the account mail in the five further languages Axonn declares.
- `packages/lagrange_web_kit`: `LagrangeWeb.Plugs.Locale` and
  `LagrangeWeb.Live.LocaleHook` resolve at run time.
- `.gatehouse.exs`: the `language.po` part of the Russian `text: [allow:]`
  entry no longer matches a file.

## Consumers

- Axonn: `apps/axonn/lib/axonn/product.ex` declares `ru` today by
  depending on the kernel's enum, and will declare `ru`, `zh`, `de`, `es`, `ja`, `id` and `hi`.
- Reelsberry and RESHER: each declares the languages it serves (`ru`), one
  section in its product module. Until it does, it serves English only.

Cost: one DSL section with one entity, two `Lagrange.Config` functions.
Escape hatch: a product that wants a different language picker reads
`Lagrange.Accounts.Locale.values/0` and draws its own; the type does not
depend on the web kit.
