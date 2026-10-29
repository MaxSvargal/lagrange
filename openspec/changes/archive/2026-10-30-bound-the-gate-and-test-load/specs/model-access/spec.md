## ADDED Requirements

### Requirement: `model-access/FR-054` — a grant expires

A grant SHALL carry the time it was made, and a periodic sweep SHALL revoke
each grant older than a day with its counters,
so a crash that skips the revoke leaves no grant behind for long.

#### Scenario: an expired grant is revoked by the sweep {#model-access/FR-054/S1}
- **WHEN** a grant is older than its lifetime and the sweep runs
- **THEN** the token no longer resolves and its spend counters are gone, and a younger grant stays
