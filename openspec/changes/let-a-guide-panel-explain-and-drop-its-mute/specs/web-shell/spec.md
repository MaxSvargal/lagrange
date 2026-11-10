## ADDED Requirements

### Requirement: `web-shell/FR-440` - a guide panel puts its actions in one row above an explained mute

A guide panel SHALL draw its actions in one row and "Don't show again" in a row below them, with a note under it when the product gives one. A panel drawn with `mutable` false SHALL draw no "Don't show again".

#### Scenario: the tick sits below the actions {#web-shell/FR-440/S1}
- **GIVEN** a guide panel with actions and a mute note
- **WHEN** it renders
- **THEN** the actions come before the tick in the footer and the note follows the tick

#### Scenario: a panel that cannot be put off has no tick {#web-shell/FR-440/S2}
- **GIVEN** a guide panel with `mutable` false
- **WHEN** it renders
- **THEN** it has no `guide-mute` input
