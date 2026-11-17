## Context

See proposal.md for why. Today:

- `Lagrange.Accounts.Locale` is an `Ash.Type.Enum` with `values: [en:, ru:]`,
  compiled into `lagrange_kernel`. `label/1` renders `dgettext("language", …)`
  inside the language's own locale, so Russian's own name is a translation in
  `packages/lagrange_kernel/priv/gettext/ru/LC_MESSAGES/language.po`.
- `LagrangeWeb.Plugs.Locale` builds `@by_tag` from `Locale.values()` at
  compile time; `LagrangeWeb.Live.LocaleHook` assigns `Locale.values()` as
  the picker's list.
- `Lagrange.Engine.Roles.OutputContract.language_name/1` hard-codes
  `en`/`ru`. Its comment says it must not reference Accounts, because of
  the domain graph baseline.
- `Lagrange.Product` is the product's Spark declaration
  (`platform/FR-035`), read at run time through `Lagrange.Product.Info`
  and `Lagrange.Config`; its verifiers (`unique.ex`, `platform_owned.ex`)
  already refuse duplicate and platform-owned values at the product's
  compile time.
- The `locale` attribute on `Lagrange.Accounts.User` is stored as text.

## Goals / Non-Goals

**Goals:** a product adds a language with one declaration line and its own
catalogues, and no Lagrange file changes.

**Non-Goals:** the catalogues themselves, and the lookup of Lagrange's
msgids in a product's catalogues (see proposal.md).

## Decisions

### D1. A `locales` section in the product declaration

```elixir
locales do
  locale :zh, name: "中文", english: "Chinese"
end
```

`name` is the language's name in itself, which the picker shows. `english`
is the name the engine gives the model. English is implicit, first and the
default, so the declaration lists only what the product adds, and the
platform's own English text is always complete.

Alternatives:
- `config :lagrange_kernel, locales: [...]`: a second place a product
  declares facts, which `platform/FR-035` rules out.
- Derive the set from `Gettext.known_locales/1` of the product's backend:
  it would offer a half-filled catalogue the moment its directory exists,
  and the names would still have to come from somewhere.
- A `default:` option: no product needs a default other than English, and
  the database's backfill for accounts that predate the column is `en`
  (`accounts/FR-010`, existing test). Add it when a product asks.

### D2. `Locale` becomes a run-time type, same module

`Lagrange.Accounts.Locale` changes from `use Ash.Type.Enum` to `use Ash.Type`
with storage `:string`. `values/0` is `[:en | declared]`, read through
`Lagrange.Config`. `cast_input/2` accepts a declared atom or its string and
refuses anything else, so a write of an unknown language is refused as
before. `cast_stored/2` maps an undeclared stored value to `:en`, logging
the value once (`platform/FR-035`'s orphaned-row rule), so a person keeps
their row. `label/1` returns the declared `name` (`"English"` for `:en`).
`default/0`, `put_current/1` and `current/1` keep their signatures.

Alternatives:
- Keep `Ash.Type.Enum` and build its values from the product at compile
  time: the kernel would compile against the product, which
  `platform/FR-035/S4` forbids.
- An `Ash.Type.NewType` of `:atom` with `one_of`: the constraint is also
  fixed when the kernel compiles.

### D3. The engine reads the English name from `Lagrange.Config`

`Lagrange.Config.locale_name(locale, :english)` (and `:name`) is the one
reader of the section; `OutputContract.language_name/1` calls it and keeps
returning `nil` for an unknown language. `Lagrange.Config` is in
`lagrange_resource`, below both the kernel and the engine, so the engine
gains no edge into Accounts and `DomainGraphBaselineTest` stays as it is.

### D4. The plug and the hook resolve at run time

`LagrangeWeb.Plugs.Locale` matches the header's primary subtag against
`Locale.values()` per request instead of a compile-time map. The list holds
at most a few atoms, so this costs nothing measurable. `LocaleHook` keeps
assigning `Locale.values()` and labels each with `Locale.label/1`.

### D5. The `language` catalogues go

`language.pot` and every `language.po` in `lagrange_kernel` are deleted, and
`Locale` no longer uses Gettext. That removes one of the Russian files that
`keep-repository-text-in-english` lists.

### Reuse record

| Candidate | Adopted? | Why |
|---|---|---|
| `Lagrange.Product` Spark DSL, `Lagrange.Product.Info` | yes | The product's declaration already lives here (`platform/FR-035`). |
| `Lagrange.Product` verifiers `unique.ex`, `platform_owned.ex` | yes | Refuse a duplicate language and a declared `:en`, as they refuse duplicate subjects. |
| `Lagrange.Config` (`lagrange_resource`) | yes | The one module a package reads the product through (`platform/FR-042`). |
| `Ash.Type.Enum` (today) | no | Values are fixed when the kernel compiles (D2). |
| `Ash.Type.NewType` with `one_of` | no | Same reason (D2). |
| `Gettext.known_locales/1` | no | Offers half-filled catalogues (D1). |
| `ex_cldr` for language names | no | Not a dependency (`mix.lock`), and a product writes two words per language. |

### Enforcement

The verifiers refuse a bad declaration at the product's compile time
(`platform/FR-035/S6`). The type refuses an undeclared write at run time.
`mix gatehouse.step text` stops matching `language.po` once it is deleted.

## Risks / Trade-offs

- [A product that serves Russian today and does not declare it falls back to
  English on the pin bump] → The CHANGELOG entry and `mix lagrange.upgrade`
  (`Lagrange.Product.Upgrade`) add `locales do locale :ru, … end` to a
  product module whose catalogues hold a `ru` directory. The upgrader keeps
  only English names in source and reads each language's own name from the
  kernel's `locales` catalogue, since repository text stays in English.
- [Reading the declaration on every cast] → `Spark.Dsl.Extension.get_entities/2`
  reads compiled module attributes. A plain function call is enough, and no cache is needed.

## Migration Plan

1. Land in Lagrange with the upgrader step.
2. Each product bumps its pin. The upgrader writes its `locales` section and
   the product's suite proves its people still read their language.
3. Rollback: pin the previous commit. Stored values are unchanged text.
