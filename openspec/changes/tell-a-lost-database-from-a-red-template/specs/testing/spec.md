## ADDED Requirements

### Requirement: `testing/FR-12200` - a template build that lost its database is the seat's fault

When a test template build fails and its error names a lost database
connection and no refusal of the server, the run SHALL build the template
once more on a test server it asks for again. When that build loses its
connection too, the run SHALL end with an error that names the seat, not
the tree, and the loop SHALL read it as an environment fault with no finding
for the coder.

#### Scenario: a build that lost its connection {#testing/FR-12200/S1}
- **WHEN** a template build ends in an error that names a lost connection
- **THEN** the error raised is the connection's, says that the seat is red, and names no red tree

#### Scenario: a refusal of the server beside a lost connection {#testing/FR-12200/S2}
- **WHEN** a template build's error names both a refusal of the server and a lost connection
- **THEN** the tree is red, as for any migration that does not build

#### Scenario: the loop reads the loss {#testing/FR-12200/S3}
- **GIVEN** a gate whose run lost the template build twice, and one whose second build passed
- **WHEN** the loop judges each
- **THEN** the first is an environment fault with no finding, and the second keeps the verdict of its own steps

#### Scenario: one loss is built again {#testing/FR-12200/S4}
- **GIVEN** a template build that loses its connection once, and one that loses it twice
- **WHEN** a run asks for its database
- **THEN** the first run gets it after two builds, and the second ends after two builds with the connection's error
