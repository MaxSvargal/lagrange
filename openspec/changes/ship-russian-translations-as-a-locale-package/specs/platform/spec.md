## ADDED Requirements

### Requirement: `platform/FR-210` - a product adds a language by its own catalogues

Every Lagrange Gettext backend SHALL, for a message its own catalogue
does not translate in the current locale, return the translation of the
first locale backend in `config :lagrange_web_kit, locales:` that holds
one, keyed by the Lagrange package, the domain, the context and the
msgid, and otherwise its msgid. A locale backend is the product's own
Gettext backend, holding the product's translations of Lagrange's
messages. Lagrange SHALL hold no catalogue for a locale other than its
`.pot` templates.

#### Scenario: a product with its own Russian catalogues reads Russian {#platform/FR-210/S1}
- **GIVEN** a product whose own Gettext backend holds `ru` translations of Lagrange's messages and is listed under `locales:`
- **WHEN** a person whose locale is `ru` receives the password reset mail and opens the sign-in page
- **THEN** the mail and the page are in Russian, from the product's own catalogues

#### Scenario: a product without it reads English {#platform/FR-210/S2}
- **WHEN** a product lists no locale backend and a person's locale is `ru`
- **THEN** every Lagrange string renders as its English msgid, and nothing fails

#### Scenario: a missing message falls back per message {#platform/FR-210/S3}
- **WHEN** the product's catalogue lacks one msgid a newer Lagrange added
- **THEN** that message renders in English and every other message in Russian

#### Scenario: the language picker names Russian in Russian {#platform/FR-210/S4}
- **GIVEN** a product listing its own locale backend under `locales:`, after Lagrange deleted its own `ru` catalogues
- **WHEN** a person opens the language picker
- **THEN** Russian is offered under its own name, from the product's own catalogue, and English under "English"

#### Scenario: a product without it does not offer Russian {#platform/FR-210/S5}
- **GIVEN** a product listing no locale backend, and a person whose stored locale is `ru`
- **WHEN** the person opens the language picker
- **THEN** only English is offered and selected, and the stored locale is unchanged

### Requirement: `platform/FR-211` - a product's translations of Lagrange are checked against Lagrange's templates

A product's check SHALL compare the catalogues of its locale backend
with the `.pot` templates that each Lagrange package in its deps ships,
failing on an obsolete msgid and reporting each untranslated one with
its count.

#### Scenario: a new Lagrange msgid is reported {#platform/FR-211/S1}
- **WHEN** a product's catalogues are checked after it upgrades to a Lagrange version that added two msgids to `lagrange_kernel`'s `mail.pot`
- **THEN** the check reports the two msgids as untranslated, and passes

#### Scenario: a removed msgid fails {#platform/FR-211/S2}
- **WHEN** the product's catalogue holds a msgid no template of that Lagrange version holds
- **THEN** the check fails naming the msgid and its catalogue
