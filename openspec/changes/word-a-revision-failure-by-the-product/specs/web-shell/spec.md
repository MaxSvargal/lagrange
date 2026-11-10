## ADDED Requirements

### Requirement: `web-shell/FR-441` — a failed revision is worded by the product first

The transcript's sentence for a failed revision SHALL follow its state's words with the product's words for the failure's subtype, the first registered pane whose `label/1` answers `{:revision_failure, subtype}`. When no pane answers, it SHALL follow them with the stored `reason["detail"]`, unbranded, as before, and with nothing when there is none.

#### Scenario: a worded subtype replaces the stored detail {#web-shell/FR-441/S1}
- **GIVEN** a pane whose `label/1` answers `{:revision_failure, "producer_lost"}`
- **WHEN** a revision failed with that subtype and a stored detail
- **THEN** its sentence carries the pane's words and not the detail

#### Scenario: an unworded subtype keeps the stored detail {#web-shell/FR-441/S2}
- **GIVEN** no pane answers the subtype
- **WHEN** a revision failed with a stored detail
- **THEN** its sentence carries the detail
