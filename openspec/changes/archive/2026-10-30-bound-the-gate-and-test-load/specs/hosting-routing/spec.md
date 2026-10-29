## ADDED Requirements

### Requirement: `routing/FR-059` — a seen hostname untouched past a certificate's life is forgotten

Each check of a seen hostname SHALL mark it touched in the current window.
The pacing sweep SHALL remove a seen hostname untouched for longer than a
certificate lives (100 days by default), so the table holds the hostnames in
use, not every hostname ever issued.

#### Scenario: an untouched seen hostname is swept {#routing/FR-059/S1}
- **WHEN** one seen hostname was last touched 101 days ago and another now
- **THEN** the sweep removes the first and keeps the second
