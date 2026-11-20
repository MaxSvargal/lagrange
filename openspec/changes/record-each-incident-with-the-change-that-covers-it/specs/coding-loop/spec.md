## ADDED Requirements

### Requirement: `coding-loop/FR-585` - status and the steward digest list incidents nobody recorded

When the repository holds `openspec/lessons.tsv`, `mix lagrange.loop status` SHALL print one line `incidents: K uncovered, oldest H h` (or `incidents: 0 uncovered`) counting the incidents of `verification/FR-1367` whose newest row names no requirement. For each health item of a kind in `loop: [health: [incident_kinds:]]` (default `stall`, `no_output`, `base_red`, `stalled`, `orphaned`, `crashed`) that opened in the last 7 days and stood open `loop: [health: [incident_hours:]]` hours or more (default 4), whether still open or closed, and for which the ledger holds no `incident` row with item `KIND:SUBJECT` dated on or after the day the item opened, `status` SHALL print one line beginning `warning:` naming the kind, the subject and the hours it stood. SUBJECT SHALL be the item's change, else the repository's name. For each such item the watch SHALL add one steward digest entry keyed `incident:KIND:SUBJECT`. Without the ledger file `status` SHALL print no `incidents:` line and no such warning. With `incident_hours: nil` it SHALL print no such warning and add no such entry. Neither SHALL change an exit status or refuse a commit.

#### Scenario: a long stall nobody recorded {#coding-loop/FR-585/S1}
- **GIVEN** a ledger with no `incident` row and a `no_output` item of repository `resher` that opened 6 hours ago and is still open
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it prints `incidents: 0 uncovered` and one `warning:` line naming `no_output`, `resher` and 6 hours, and exits 0

#### Scenario: a recorded or short item warns nothing {#coding-loop/FR-585/S2}
- **GIVEN** a `stall` item of change `add-x` that stood 5 hours with an `incident` row of item `stall:add-x` dated the day it opened, and a `crashed` item that stood 2 hours with no row
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it prints no `warning:` line for either item

#### Scenario: one digest entry per item {#coding-loop/FR-585/S3}
- **GIVEN** the item of S1
- **WHEN** the watch ticks three times
- **THEN** the steward digest of the day holds one entry keyed `incident:no_output:resher`

#### Scenario: no ledger {#coding-loop/FR-585/S4}
- **GIVEN** a repository without `openspec/lessons.tsv` and the item of S1
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it prints no `incidents:` line and no `warning:` line for the item
