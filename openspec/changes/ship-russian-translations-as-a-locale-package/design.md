## Context

`keep-repository-text-in-english` made Lagrange's repository text English
and left the Russian catalogues and the Russian prompt examples under
temporary allowlist entries naming this change. Gettext compiles
catalogues into the backend module at compile time from the backend's own
`priv`, so a dependency cannot add messages to a Lagrange backend.

## Decisions

### D1. Fall back through `handle_missing_translation`

`Gettext.Backend` lets a backend override `handle_missing_translation/5`
and `handle_missing_plural_translation/7`. Each Lagrange backend overrides
them: for each module in `config :lagrange_web_kit, locales:` (read in
web kit's Config module), call its `lgettext/5` with the domain
`"<lagrange package>/<domain>"`, and return the first `{:ok, text}`; else
the English msgid, interpolated. The package prefix keeps two packages'
`mail` domains apart in one locale backend. `LagrangeWeb.Gettext.translate/2`
already falls back to a product backend the same way; this generalizes it.

Rejected: Gettext's `priv:` pointing at the locale package (compile-time,
one directory per backend, and a dependency would reach into a product's
deps path); a runtime `.po` loader (no Gettext support, and a parse per
boot).

### D2. The locale package's layout

`lagrange_locale_ru/priv/gettext/ru/LC_MESSAGES/<lagrange package>/<domain>.po`
compiled by one backend, `LagrangeLocaleRu.Gettext`, which the product
lists. Its version follows Lagrange's minor version; its `mix.exs` names
the Lagrange range it translates.

### D3. The check against Lagrange's templates

A gatehouse task, run in the locale package's CI, reads the `.pot`
templates of the Lagrange packages it depends on (from its deps path) and
runs `gettext.merge` in memory: an obsolete msgid fails, an untranslated
one is reported with a count. Lagrange's side is the existing `gettext`
gate step: a committed `.pot` is what a fresh extract writes.

### D4. Prompt examples

The shipped template gains one placeholder per example list, for example
`{{ examples.progress }}`, filled from the engine's `prompt` domain: msgctxt
the subject (`reader.progress`), msgid a key such as "progress examples",
whose English source is empty, and each listed locale backend's
translation joined. The English examples stay inline in the template.
This replaces task 2.4 of `split-the-core-from-the-agent-studio`, which
deleted the Russian examples outright: a classifier that has seen Russian
progress questions keeps reading them.

### D5. Order

1. The fallback and the engine domain in Lagrange, with the `ru`
   catalogues still in place (nothing changes for a reader).
2. The locale package, filled from the current `ru` catalogues and the
   Russian example phrases, checked by D3.
3. The three products add the dependency.
4. Lagrange deletes `priv/gettext/ru/**` and the Russian examples, and a
   person drops the two allowlist entries.

### D6. A language's name and the languages offered

`Lagrange.Accounts.Locale.label/1` renders `dgettext("language",
"Russian")` inside the language's own locale, so the endonym in the
picker is a translation in `lagrange_kernel`'s `ru` catalogue today.
After step 4 of D5 it comes from the locale package through D1's
fallback, keyed `lagrange_kernel` / `language` / `Russian`; the locale
package SHALL carry it, and the check of D3 reports it like any other
msgid. The picker (`LagrangeWeb.LocaleHook`, `assign(:locales,
Locale.values())`) offers `en` and each locale a listed backend
translates, so a product without the locale package does not offer a
language it would render in English. A person whose stored locale is
not offered keeps it, reads English (`platform/FR-210/S2`) and sees
`en` selected. The number separators in `LagrangeWeb.Format`
(`@separators`, keyed `"ru"`) stay in Lagrange: they are not text and
hold no Cyrillic.

## Reuse record (Principle XI)

- Gettext's `handle_missing_translation/5` (D1) and `lgettext/5`.
- `LagrangeWeb.Gettext.translate/2`'s fallback, generalized.
- The `gettext` gate step in `ops/lib/gates.ex` for `.pot` freshness.
- `mix gettext.merge` for D3.
- Rejected: an `ex_cldr` dependency for language names (the endonym comes
  from each catalogue, `keep-repository-text-in-english` D7).

## Risks

- Products must add the dependency before step 4, or their Russian
  readers see English. Step 4 waits for all three.
- A msgid changed in Lagrange shows English in Russian products until the
  locale package catches up; D3 reports it.
