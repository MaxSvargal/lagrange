## ADDED Requirements

### Requirement: `testing/FR-1491` - small lanes merge within the memory cap

The item merge SHALL NOT put items in one lane whose recorded peaks sum past the lane RSS cap less a margin; an item without a record SHALL count its directory's recorded peak.

#### Scenario: heavy browser files stay in separate lanes {#testing/FR-1491/S1}
- **GIVEN** three items under the directory's time floor whose recorded peaks are 2 GB each and a 4 GB cap
- **WHEN** the items are merged
- **THEN** no merged lane holds more than one of them
