## ADDED Requirements

### Requirement: `verification/FR-1258` — the lane protocol tells lanes where a gate run logs

`lagrange-lane-protocol` SHALL have a section that tells the agent to read a gate run's output
from the log path the run prints (`testing/FR-1276`), never to redirect a gate run to a file it
names, and, when a gate run reports a holder silent (`testing/FR-935`), to say so in the
hand-back and not to kill the holder. The installed copies for Claude and Cursor SHALL carry the
same text.

#### Scenario: the protocol names the path {#verification/FR-1258/S1}
- **GIVEN** the shipped `lagrange-lane-protocol` skill
- **WHEN** its text is read
- **THEN** it holds a gate-log section naming the printed log path and "holder silent"

#### Scenario: installed copies agree {#verification/FR-1258/S2}
- **GIVEN** the skills installed for Claude and for Cursor into a scratch project
- **WHEN** each `lagrange-lane-protocol` is read
- **THEN** both hold the section of S1
