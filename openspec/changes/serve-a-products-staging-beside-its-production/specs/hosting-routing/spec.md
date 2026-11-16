## ADDED Requirements

### Requirement: `routing/FR-062` - a label another instance occupies is reserved

The reserved set of `routing/FR-043` SHALL also hold every first label that another instance's base domain occupies under this instance's base domain, read from the release's configuration at runtime. The allocator SHALL walk past such a label as it walks past any reserved one. An explicit choice of such a label for a derived hostname SHALL be refused with a message naming the label and saying another instance of the product serves under it.

#### Scenario: a project named stage gets another address on production {#routing/FR-062/S1}
- **GIVEN** a production release whose base domain is `axonn.io` and whose configuration names `stage` as another instance's label
- **WHEN** a label is allocated for a project named `Stage`
- **THEN** an address is returned and its label is not `stage`

#### Scenario: an explicit sibling label is refused with the reason {#routing/FR-062/S2}
- **GIVEN** the same release
- **WHEN** a derived hostname `stage.axonn.io` is registered directly
- **THEN** it is refused, and the message names `stage` and another instance of the product

#### Scenario: a separate registrable domain reserves nothing {#routing/FR-062/S3}
- **GIVEN** a production release whose base domain is `axonn.io` and whose sibling instance serves `axonn-stage.io`
- **WHEN** a label is allocated for a project named `Stage`
- **THEN** its label is `stage`
