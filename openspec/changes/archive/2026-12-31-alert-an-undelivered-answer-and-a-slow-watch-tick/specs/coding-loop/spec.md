## ADDED Requirements

### Requirement: `coding-loop/FR-2155` - a decided answer with no delivery is an alert

The health pass SHALL raise one orchestrator item `answer:undelivered:ROOT` when an open decided ask of ROOT has had no delivery started for over `undelivered_minutes` (default 15) since its decision. The item SHALL name the count, the oldest run and whether a watch ticks for ROOT: a fresh tick row with its waiting work's cause, a stale one with its last tick time, or none. It SHALL resolve when no such answer is left.

#### Scenario: a repository with no watch {#coding-loop/FR-2155/S1}
- **GIVEN** a root with two asks decided 20 minutes ago, no `delivery_started` event and no tick row
- **WHEN** the health pass runs
- **THEN** one item `answer:undelivered:ROOT` names 2 answers, the oldest run and "no watch has ticked for ROOT"

#### Scenario: a ticking watch names its cause {#coding-loop/FR-2155/S2}
- **GIVEN** a root with an ask decided 20 minutes ago and a fresh tick row whose work's cause is `limit_wait`
- **WHEN** the health pass runs
- **THEN** the item says a watch ticks for ROOT and names `limit_wait`

#### Scenario: a started delivery resolves it {#coding-loop/FR-2155/S3}
- **GIVEN** the item of S1 and a `delivery_started` event for each run after it
- **WHEN** the health pass runs again
- **THEN** the item resolves

### Requirement: `coding-loop/FR-2156` - a slow watch tick is an alert that names its hottest frame

The watch SHALL keep the length and hot frames of its last `slow_ticks` (default 3) ticks in its tick row. The health pass SHALL raise one orchestrator item `watch:slow:ROOT` when each of those ticks took over `tick_budget_seconds` (default 30), naming their lengths and the frame with the highest share, and SHALL resolve it after a tick under the budget. The `watch:ROOT` finding SHALL name the last tick's length and hottest frame when the row holds them.

#### Scenario: three slow ticks name the withdraw frame {#coding-loop/FR-2156/S1}
- **GIVEN** a tick row whose last three ticks took 58, 61 and 62 s with hot frame `Lagrange.Loop.Inbox.withdraw/3` at 73%
- **WHEN** the health pass runs
- **THEN** one item `watch:slow:ROOT` names the three lengths and `Lagrange.Loop.Inbox.withdraw/3=73%`

#### Scenario: one slow tick is no alert {#coding-loop/FR-2156/S2}
- **GIVEN** a tick row whose last ticks took 62, 4 and 5 s
- **WHEN** the health pass runs
- **THEN** no `watch:slow:ROOT` item is open

#### Scenario: a stale watch names its last tick {#coding-loop/FR-2156/S3}
- **GIVEN** a tick row last written 40 minutes ago whose last tick took 2087889 ms with hot frame `Lagrange.Loop.Inbox.withdraw/3` at 93%
- **WHEN** the health pass runs
- **THEN** the `watch:ROOT` item names 2087889 ms and `Lagrange.Loop.Inbox.withdraw/3=93%`
