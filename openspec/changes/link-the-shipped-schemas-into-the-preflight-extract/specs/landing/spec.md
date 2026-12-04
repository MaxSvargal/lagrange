## ADDED Requirements

### Requirement: `coding-loop/FR-1951` - the preflight extract reads the shipped schemas

When the extract of `coding-loop/FR-315` holds no `openspec/schemas`, the
preflight SHALL link it to the workflow schemas of the `gatehouse_openspec`
the product resolved, so a change on a shipped schema validates in the
extract as it does in the product's checkout.

#### Scenario: a change on a shipped schema with no schemas in the repository {#coding-loop/FR-1951/S1}
- **GIVEN** a base commit with no `openspec/schemas` and a change on `lagrange-minimal` with `skip_specs: true`
- **WHEN** the preflight runs for the change with the real `openspec` validation
- **THEN** it returns no reason
