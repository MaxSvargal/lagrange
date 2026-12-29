## ADDED Requirements

### Requirement: `coding-loop/FR-10242` - a landing builds the migration chain it changes

When `mix lagrange.ship` merges a branch that changes a project's migrations
(`priv/repo/*migrations/`), it SHALL build that project's whole migration
chain on a scratch database through the project's test helper before the
push. A branch whose chain does not build SHALL stay off `main`, as red, and
its finding SHALL name the migration file in the failure's output. The next
branch SHALL go on.

#### Scenario: a merged chain that does not build {#coding-loop/FR-10242/S1}
- **GIVEN** a branch whose migration fails to build on the merged chain, and two other branches, one with a migration that builds
- **WHEN** `mix lagrange.ship` runs on the three
- **THEN** the first is red, its finding names its migration file, the other two land, and the chain was built once for each branch that changed a migration
