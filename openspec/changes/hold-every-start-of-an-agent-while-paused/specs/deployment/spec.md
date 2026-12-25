## ADDED Requirements

### Requirement: `deployment/FR-12244` - a proof the host lost starts a new proof, never a repair

When the proof `lagrange-green` waits on ends with exit 75, 130, 137 or 143, refused for room, cancelled or killed, `lagrange-green` SHALL write neither `lagrange-green-failed` nor a record of the tip and SHALL leave `green`. After 75 or 137 it SHALL prove the newest tip again at once, three lost proofs at most, and SHALL then exit 75; after 130 or 143 it SHALL exit 75. This holds over the last sentence of `deployment/FR-2217`; every exit neither names SHALL mark main red as that sentence says.

#### Scenario: a killed proof is made again and marks nothing red {#deployment/FR-12244/S1}
- **GIVEN** a main tip whose proof is killed, then refused for room, then passes
- **WHEN** `lagrange-green` runs once
- **THEN** it starts three proofs of the tip and records `passed`; when every proof is killed it stops after three, exits 75 and leaves no `lagrange-green-failed`
