## Context

`keep-repository-text-in-english` made Lagrange's repository text English
and left the Russian catalogues and the Russian prompt examples under
temporary allowlist entries naming this change. Gettext compiles
catalogues into the backend module at compile time from the backend's own
`priv`, so a dependency cannot add messages to a Lagrange backend.

The owner decided on 2026-11-05 that the Russian text lives "in each
product" (SCR-001): Lagrange ships `.pot` templates only, and Axonn,
Reelsberry and RESHER each carry their own `ru` translations. An
earlier draft of this change put them in a shared `lagrange_locale_ru`
repository; D2, D3, D5 and D6 now read for the product's own backend.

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

Rejected: Gettext's `priv:` pointing at a product's directory
(compile-time, one directory per backend, and a Lagrange package would
reach into the product's tree); a runtime `.po` loader (no Gettext
support, and a parse per boot).

### D2. The product's layout

`<product>/priv/gettext/ru/LC_MESSAGES/<lagrange package>/<domain>.po`,
compiled by a backend of the product (its existing one, or one kept for
Lagrange's messages), which the product lists under `locales:`. The
product's own messages stay in its own domains; the package prefix keeps
Lagrange's apart. The Lagrange version it translates is the one in the
product's `mix.lock`; no separate range is declared.

Rejected: a shared `lagrange_locale_ru` repository (the owner's decision,
SCR-001; it would also tie three products' releases to a fourth
repository with no owner).

### D3. The check against Lagrange's templates

A gatehouse task, run in each product's gate, reads the `.pot`
templates of the Lagrange packages in the product's deps path and runs
`gettext.merge` in memory against the product's catalogues for those
packages: an obsolete msgid fails, an untranslated one is reported with
a count. Lagrange's side is the existing `gettext`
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

1. The fallback, the engine domain and the check task in Lagrange,
   with the `ru` catalogues still in place (nothing changes for a
   reader).
2. Each product copies the current `ru` catalogues and the Russian
   example phrases into its own `priv/gettext` (D2), lists its backend
   under `locales:`, and runs the check of D3. These are product tasks
   (tasks.md, "Handoff to the products"), not Lagrange's.
3. Lagrange deletes `priv/gettext/ru/**` and the Russian examples, and a
   person drops the two allowlist entries in the same commit.

### D6. A language's name and the languages offered

`Lagrange.Accounts.Locale.label/1` renders `dgettext("language",
"Russian")` inside the language's own locale, so the endonym in the
picker is a translation in `lagrange_kernel`'s `ru` catalogue today.
After step 3 of D5 it comes from the product's own catalogue through
D1's fallback, keyed `lagrange_kernel` / `language` / `Russian`; the
product's catalogue SHALL carry it, and the check of D3 reports it like
any other msgid. The picker (`LagrangeWeb.LocaleHook`, `assign(:locales,
Locale.values())`) offers `en` and each locale a listed backend
translates, so a product without its own `ru` catalogue does not offer a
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

- Products must copy their catalogues before step 3 of D5, or their
  Russian readers see English. Step 3 waits for all three products.
- A msgid changed in Lagrange shows English in a Russian product until
  that product translates it; D3 reports it on the product's upgrade.
- Three copies of the same Russian text drift apart over time. Accepted
  by the owner's decision: each product words its interface its own way.
