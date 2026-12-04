## Context

`lagrange_ai` and `lagrange_payments` ship integration items but have
no Gettext backend, so `mix gettext.extract` cannot find their texts.
The `gettext` gate step runs `gettext.extract --check-up-to-date` in
each package.

Reuse record: the item files, the `gettext` gate step, the
`platform/FR-211` product check, the `.pot` format. New: one writer
task.

## Decisions

### D1 A writer over the item files, not a backend per package

`mix lagrange_gen.items.pot` reads `priv/items/*/item.yaml`,
`priv/item.yaml` and their declaration files and writes the template.
Alternative: give each item package a Gettext backend and a
compile-time `dgettext_noop` module, as Axonn does (rejected: two
backends and a compile dependency for a text list).

### D2 One domain, `integrations`

Axonn already reads the `integrations` domain; the template keeps that
name, so its catalogues move without renaming a msgid.

### D3 The msgid is the trimmed English text

As Axonn's module does, so a product whose catalogue lacks a text shows
the catalog's English unchanged.

## Risks

- An item text edited for wording becomes a new msgid and its old
  translation is obsolete; the product check reports both, and the
  translator moves the line.

## Open questions

None. Where translations live is the owner's SCR-001 decision.
