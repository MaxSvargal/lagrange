## ADDED Requirements

### Requirement: `platform/FR-345` - every catalog item text ships as a translation template

Each Lagrange package that ships catalog items SHALL ship
`priv/gettext/integrations.pot` holding, as msgids in the
`integrations` domain, each item's name and summary and each of its
secrets' `needed_for` and settings' `describes`, trimmed, each with its
item file as reference. The gate SHALL fail when the template differs
from the item files.

#### Scenario: every card text is a msgid {#platform/FR-345/S1}
- **GIVEN** an item with a name, a summary, one secret and one setting
- **WHEN** the writer runs
- **THEN** the template holds those four texts, trimmed, and the item file's path as reference

#### Scenario: a stale template fails {#platform/FR-345/S2}
- **GIVEN** a current template
- **WHEN** the item's summary changes and the writer runs with `--check`
- **THEN** it fails naming the package and the changed msgid

#### Scenario: a product sees the new text untranslated {#platform/FR-345/S3}
- **GIVEN** a product catalogue that translates every msgid of the template
- **WHEN** an item gains a setting and the product's `platform/FR-211` check runs
- **THEN** it reports the setting's `describes` as untranslated, and passes
