## ADDED Requirements

### Requirement: `monitoring-console/FR-024` - Machines shows its facts and panels from the machine's records

A machine's page SHALL show its OS from the batch resource, its RAM as used plus free memory at the last sample, its uptime and its agent's version, a chart of CPU busy per state, a chart of page cache, and its busy hours as the mean CPU busy per weekday and hour over the last 28 days from the hour rollups.

#### Scenario: facts from the last batch {#monitoring-console/FR-024/S1}
- **GIVEN** a source whose last batch has `os.type` `unix`, `service.version` `0.9.1`, 10 GB used and 6 GB free memory and uptime 3 days
- **WHEN** an operator opens its Machines page
- **THEN** the facts read OS unix, RAM 16 GB, up 3 days and agent 0.9.1

#### Scenario: CPU by state and page cache {#monitoring-console/FR-024/S2}
- **GIVEN** a source that sent CPU busy per state and cached memory over the last hour
- **WHEN** an operator opens its Machines page
- **THEN** the CPU by mode chart has a line per state and the page cache chart has the cached bytes

#### Scenario: busy hours per weekday and hour {#monitoring-console/FR-024/S3}
- **GIVEN** CPU hour rollups of 28 days, busiest on Mondays at 14:00
- **WHEN** an operator opens its Machines page
- **THEN** the busy hours grid marks Monday 14:00 as its busiest cell

### Requirement: `monitoring-console/FR-025` - Gates shows each step's slot wait and peak memory

The Gates page SHALL show each step's median slot wait from its `gate_step` records' `queued_ms`, in seconds, and its peak memory from their `peak_mb`.

#### Scenario: slot wait from queue time {#monitoring-console/FR-025/S1}
- **GIVEN** three compile steps with `queued_ms` 1000, 2500 and 4000 and `peak_mb` 500, 700 and 600
- **WHEN** an operator opens Gates
- **THEN** compile reads slot wait 2.5 s and peak memory 700 MB

### Requirement: `monitoring-console/FR-026` - Delivery shows questions and SCRs per change

The Delivery page SHALL show the questions per change, counted as the asks of the change opened in the range, with their median answer time, and the SCRs and rewritten tasks per change from the change's state, in its figures and in its per-change table.

#### Scenario: questions per change {#monitoring-console/FR-026/S1}
- **GIVEN** change `c1` with two asks answered in 1 and 3 hours and one ask still open, all in the range
- **WHEN** an operator opens Delivery
- **THEN** `c1` reads 3 questions and a median answer time of 2 h

#### Scenario: SCRs per change {#monitoring-console/FR-026/S2}
- **GIVEN** change `c1` whose state reads `scrs` 2 and `rewritten` 1 and change `c2` with none
- **WHEN** an operator opens Delivery
- **THEN** SCRs per change reads 1.0 and `c1`'s row reads 2 SCRs and 1 rewritten task

### Requirement: `monitoring-console/FR-027` - an empty figure says why it is empty

A figure, chart, list or panel with no record SHALL say which holds: no writer reports it yet, this source sends none, or none arrived in the range. No page SHALL show a mark without its reason, and an empty list SHALL say it is empty.

#### Scenario: a source that never sent a figure {#monitoring-console/FR-027/S1}
- **GIVEN** a source that sent CPU and memory but never network
- **WHEN** an operator opens its Machines page
- **THEN** the Network chart says the machine's agent sends none, not that none arrived in the range

#### Scenario: an empty spend list {#monitoring-console/FR-027/S2}
- **GIVEN** no turn event in the last day
- **WHEN** an operator opens Spend with range 1d
- **THEN** the per-change and per-day lists each say no turn arrived in the range
