## ADDED Requirements

Reason (`platform/FR-072`): a business refusal today is whatever text an action's author wrote, with no stable name to test, search or translate.

### Requirement: `platform/FR-261` — a refusal is declared once with a code, a field and a text

A module that uses `Lagrange.ActionRefusal` SHALL declare each refusal with an atom `code`, an optional `field` and an English `text` message id. `Lagrange.ActionRefusal.error/3` SHALL return an Ash invalid-class error that carries the catalogue, the code, the field, the message id and the values. `codes/1` SHALL list a catalogue's codes.

#### Scenario: a refusal carries its parts {#platform/FR-261/S1}
- **GIVEN** a catalogue declaring `:stock_insufficient` on `:quantity` with the text "Not enough stock: %{left} left"
- **WHEN** `error(Catalogue, :stock_insufficient, left: 3)` is called
- **THEN** the error holds the code, the field `:quantity`, the message id and `left: 3`, and is of Ash's invalid class

#### Scenario: the codes are listed {#platform/FR-261/S2}
- **GIVEN** the same catalogue with a second refusal `:stock_reserved`
- **WHEN** `codes/1` is called
- **THEN** it returns both codes

### Requirement: `platform/FR-262` — a code outside the catalogue is refused

A literal code that the named catalogue does not declare SHALL fail the build naming the catalogue and its codes. A code computed at run time that the catalogue does not declare SHALL raise `ArgumentError` naming it.

#### Scenario: a typo in a literal {#platform/FR-262/S1}
- **GIVEN** the catalogue above
- **WHEN** a module calls `error(Catalogue, :stock_insuficient, left: 3)` and compiles
- **THEN** the build fails naming `:stock_insuficient` and the declared codes

#### Scenario: a computed code {#platform/FR-262/S2}
- **GIVEN** the catalogue above and a code held in a variable that is not declared
- **WHEN** `error/3` runs with it
- **THEN** it raises `ArgumentError` naming the code

### Requirement: `platform/FR-263` — the text is shown in the person's locale and is never blank

Translating a refusal SHALL use the viewer's locale and the catalogue's gettext domain, with the values filled in. A message id with no translation in that locale SHALL show the English text with the values filled in.

#### Scenario: a translated refusal {#platform/FR-263/S1}
- **GIVEN** a translation of the id into another locale and a viewer in that locale
- **WHEN** the error is translated
- **THEN** the text is the translation with `left` filled in

#### Scenario: a missing translation {#platform/FR-263/S2}
- **GIVEN** a viewer in a locale with no translation for the id
- **WHEN** the error is translated
- **THEN** the text is the English id with `left` filled in, and not blank
