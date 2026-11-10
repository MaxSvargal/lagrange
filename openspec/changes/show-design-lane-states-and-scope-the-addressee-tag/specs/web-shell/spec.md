## ADDED Requirements

### Requirement: `web-shell/FR-442` — a candidate's ending is drawn and folds into its lane

The transcript SHALL draw a `variant_ended` harness event for every outcome. A complete and a stopped ending SHALL take their words from the product's panes, and SHALL fall back to the kit's words when no pane gives any. A harness event whose payload names a designer SHALL be spoken by that designer, so it folds into that designer's progress row, and the row shows the latest notice.

Evidence: BUG-049 on `axonn/slava-ux-mvp`, where a finished design's lane still read "Thinking" (in Russian).

#### Scenario: a finished candidate reads finished {#web-shell/FR-442/S1}

- **WHEN** a designer's thinking notice is followed by that designer's complete `variant_ended`
- **THEN** that designer's progress row shows the ending's words, not the thinking

#### Scenario: lanes do not fold together {#web-shell/FR-442/S2}

- **WHEN** two designers' notices interleave
- **THEN** each designer has its own progress row

### Requirement: `web-shell/FR-443` — the addressee tag is drawn only with a label

The composer SHALL draw the addressee tag only when the product gives the addressee a label, and the tag SHALL read "To: " followed by the label, localised. With no label no tag SHALL be drawn, and the form SHALL still post the addressee.

Evidence: BUG-055 on `axonn/slava-ux-mvp`.

#### Scenario: no label, no tag {#web-shell/FR-443/S1}

- **WHEN** the product gives an addressee with a nil label
- **THEN** no tag is drawn and the form posts the addressee

#### Scenario: a label is a tag {#web-shell/FR-443/S2}

- **WHEN** the product gives the label `Design 1`
- **THEN** the tag reads `To: Design 1`, translated in a Russian session
