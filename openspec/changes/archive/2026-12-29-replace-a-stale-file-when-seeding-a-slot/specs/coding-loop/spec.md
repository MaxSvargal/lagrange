## ADDED Requirements

### Requirement: `coding-loop/FR-2144` - seeding a slot replaces a file already there

Seeding a slot from a warm seed (`coding-loop/FR-446`) SHALL replace a file already at a dependency's path in the slot, read only or not, with the seed's file, and SHALL copy the file only when linking it fails after that file is removed.

#### Scenario: a read-only file already in the slot is replaced by the seed's {#coding-loop/FR-2144/S1}
- **GIVEN** a seed's read-only git pack file and a read-only file of other content at its path in the slot
- **WHEN** the file is linked into the slot
- **THEN** the slot's file is the seed's, hard-linked
