## ADDED Requirements

### Requirement: `testing/FR-1205` - the plugin guards contracts and derived regions in every project

The Claude Code plugin SHALL register, for every project that installs it, a guard that refuses an agent's write to a change's `contract.yaml` and a guard that refuses an edit whose old or new text includes an `ash-derived` region marker. Each refusal SHALL name the command or template that makes the change instead.

#### Scenario: an edit inside a derived region of a product {#testing/FR-1205/S1}
- **GIVEN** a product with the plugin installed and no hooks of its own, and a spec file with an `<!-- ash-derived:start -->` region
- **WHEN** an agent edits a line between the region's markers
- **THEN** the edit is refused with a message naming `mix gatehouse.openspec.ash_sync`, and the file is unchanged

#### Scenario: a write to a change's contract in a product {#testing/FR-1205/S2}
- **GIVEN** the same product and a change with `contract.yaml`
- **WHEN** an agent writes that file
- **THEN** the write is refused with a message naming the SCR template; a write to the change's `proposed/contract.yaml` passes
