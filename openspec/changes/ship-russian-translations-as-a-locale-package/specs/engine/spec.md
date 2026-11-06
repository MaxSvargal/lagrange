## ADDED Requirements

### Requirement: `engine/FR-590` - a shipped prompt takes example phrases from translation data

A shipped prompt template SHALL hold English text only. The examples of a
user's phrasing a template shows the model in other languages SHALL come
from the engine's `prompt` Gettext domain, one msgid per example list
under the template's subject as context, translated by every locale
backend the product lists (the product's own catalogues), so a product
reads its users' languages without a prompt version of its own.

#### Scenario: Russian progress questions reach the reader {#engine/FR-590/S1}
- **GIVEN** a product listing its own locale backend, which translates the `prompt` domain into Russian
- **WHEN** the `reader.progress` prompt renders
- **THEN** it holds the English examples and the Russian example phrases the product's own catalogue translates

#### Scenario: no locale backend, English examples only {#engine/FR-590/S2}
- **WHEN** a product lists no locale backend
- **THEN** the rendered prompt holds the English examples and no placeholder text
