## ADDED Requirements

### Requirement: `testing/FR-1609` - the commit hook's gate takes the route when no verdict stands

When the record holds no green precommit verdict on the staged tree, the pre-commit hook's gate SHALL ask the route of the runner's gate (`coding-loop/FR-723`). When the route answers a seat it SHALL judge the tree on that seat and record that verdict on the staged tree, and no step SHALL run in the checkout. It SHALL run the gate in the checkout only when the route answers local, the seat refuses, or `GATEHOUSE_LOCAL_ONLY=1` is set.

#### Scenario: no verdict and a seat route judge the tree on the seat {#testing/FR-1609/S1}
- **GIVEN** a repository with the hook installed, no verdict on the staged tree and a stub route that answers a stub seat
- **WHEN** an agent commits
- **THEN** the stub seat received the staged tree, the record holds its verdict on that tree, and no gate step ran in the checkout

#### Scenario: a local answer runs the gate here {#testing/FR-1609/S2}
- **GIVEN** the same repository with `GATEHOUSE_LOCAL_ONLY=1`
- **WHEN** an agent commits
- **THEN** the gate ran in the checkout and the stub seat received nothing

### Requirement: `testing/FR-1610` - a green verdict on the staged tree passes the commit with no Mix VM

When the record holds a green precommit verdict on the staged tree, the pre-commit hook SHALL pass the commit without starting `mix`, reading the record with `verdict-green.exs`.

#### Scenario: a recorded green tree starts no mix {#testing/FR-1610/S1}
- **GIVEN** a green precommit row on the staged tree and a stub `mix` on the path that records each call
- **WHEN** a runner commits
- **THEN** the commit is made and the stub recorded no call
