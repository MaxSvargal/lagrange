## ADDED Requirements

### Requirement: `coding-loop/FR-175` - the loop's person items reach the owners of the change

A person item (`coding-loop/FR-054`) about a change SHALL carry
`persons:`, the owners (`verification/FR-1136`) of the capabilities the
change touches, or none when no touched capability has owners. The
`on_wait` command (`coding-loop/FR-010`) SHALL receive `persons:` with
the item. `inbox --for person NAME` and its MCP tool SHALL list the
items whose `persons:` name NAME and the items with no `persons:`, and
`inbox --for person` with no name SHALL list all of them as today.
`mix gatehouse.openspec.person --person NAME` SHALL list the person
queue's items for changes touching a capability NAME owns and the items
for changes touching no owned capability. An answer to an item from a
person not in its `persons:` SHALL be accepted and recorded with who
answered, so an absent owner never stalls the loop.

#### Scenario: a question about a billing change {#coding-loop/FR-175/S1}
- **GIVEN** `owners: %{"billing" => ["ana@x"]}` and a running change touching `billing` whose coder asks a person-addressed question
- **WHEN** ana@x and ivan@x each run `inbox --for person` with their names
- **THEN** ana@x sees the item, ivan@x does not, and `on_wait` received `persons: ["ana@x"]`

#### Scenario: no owners, everyone sees it {#coding-loop/FR-175/S2}
- **GIVEN** a person item about a change touching only unowned capabilities
- **WHEN** ivan@x runs `inbox --for person ivan@x`
- **THEN** the item is listed

#### Scenario: another person answers {#coding-loop/FR-175/S3}
- **GIVEN** the item of S1
- **WHEN** ivan@x answers it
- **THEN** the loop takes the answer and the run event names ivan@x as who answered
