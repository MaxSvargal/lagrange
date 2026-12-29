## ADDED Requirements

### Requirement: `coding-loop/FR-12296` - a pause of the whole loop holds every start of an agent

While a hold on `all` stands for a repository, its watch SHALL start no agent process of any kind: no new change, no repair of main or of a train, no review of a train, and no delivery to a parked, answered or stopped run. A held start SHALL count as no failure. A recorded answer SHALL be kept and delivered after the lift. A process that runs at the moment of the pause SHALL end by itself. Work without an agent, landing among it, SHALL go on. A loop a person starts by command SHALL NOT be refused.

#### Scenario: a new change waits for the lift {#coding-loop/FR-12296/S1}
- **GIVEN** a planned change and a hold on `all`
- **WHEN** the watch ticks, the hold is lifted and the watch ticks again
- **THEN** the first tick starts nothing and the second starts the change

#### Scenario: a repair of a red main waits for the lift {#coding-loop/FR-12296/S2}
- **GIVEN** a red main and a hold on `all`
- **WHEN** the watch ticks three times, the hold is lifted and the watch ticks again
- **THEN** no repair starts under the hold, its item names the pause and counts no failure, and the last tick starts the repair

#### Scenario: neither a review nor a repair of a train starts {#coding-loop/FR-12296/S3}
- **GIVEN** a landing no review has read and a hold on `all`
- **WHEN** the watch ticks, or a review that ran at the pause reports a blocking money finding
- **THEN** no review and no repair starts, the finding is an inbox item that names the pause, and the review starts after the lift

#### Scenario: an answer is kept and delivered after the lift {#coding-loop/FR-12296/S4}
- **GIVEN** a parked run answered by a person, or by the watch itself, under a hold on `all`
- **WHEN** the watch ticks, the hold is lifted and the watch ticks again
- **THEN** no delivery starts under the hold, the answer stays recorded, and the last tick delivers it

#### Scenario: landing goes on {#coding-loop/FR-12296/S5}
- **GIVEN** a queued landing and a hold on `all`
- **WHEN** the watch ticks
- **THEN** the lander starts

### Requirement: `coding-loop/FR-12297` - static steps the host stopped judge no tip

When the static steps of a main tip end because the host had no room, at a deadline or by a kill (exit 75, 124, 137 or 143), the watch SHALL record no verdict for the tip, SHALL start no repair for it and SHALL judge it again on a later tick.

#### Scenario: a lost check is made again {#coding-loop/FR-12297/S1}
- **GIVEN** a main tip whose static steps end with 75, 124 or 137
- **WHEN** the watch ticks again and the steps end with 1
- **THEN** the lost checks left no verdict and the last one records the tip red
