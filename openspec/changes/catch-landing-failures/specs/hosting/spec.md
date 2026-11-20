## ADDED Requirements

### Requirement: `sandbox/FR-320` - a waiting start fits by what its placement would reserve

The capacity wait SHALL decide whether a waiting start has room by the
memory its placement would reserve on launch, the same amount the
placement step reserves, and SHALL NOT decide it by the sandbox's memory
cap.

#### Scenario: a start whose cap does not fit but whose reservation does {#sandbox/FR-320/S1}
- **GIVEN** an available gateway of 2000 MB with 1500 MB reserved, and a waiting sandbox with a 1536 MB cap whose environment's readings put its reservation at 256 MB
- **WHEN** the capacity wait checks for room
- **THEN** it finds room for the sandbox, while a bare request for 1536 MB finds none
