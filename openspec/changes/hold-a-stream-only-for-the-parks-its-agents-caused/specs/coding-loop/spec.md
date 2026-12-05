## ADDED Requirements

### Requirement: `coding-loop/FR-715` - the park share counts only parks the stream's agents caused

The stream breaker's park share SHALL count only runs whose recorded
cause is `own`. Runs with cause `host`, `harness`, `dependency`,
`person` or `machine`, and runs withdrawn under `coding-loop/FR-714`,
SHALL be left out of both the count and the window. A park recorded
while the host's 5-minute load per core was over `load_per_core` SHALL be
read as cause `host` with class `load` when no other cause is recorded.
No share SHALL be read, and no hold placed, until the window holds
`park_min` own parks (default 3). At each tick the watch SHALL re-read
every active `stream:` hold under this rule and lift each whose window no
longer breaches, appending a `hold_lifted` row that names the share read.

#### Scenario: gate parks on an overloaded host hold nothing {#coding-loop/FR-715/S1}
- **GIVEN** stream `core` whose last ten runs are six parks from gates recorded while the load per core was 2.4 over a `load_per_core` of 2.0, and four converged runs
- **WHEN** the breaker reads the window with `park_ceiling` 0.3
- **THEN** the stream is not held and the six parks read as cause `host` class `load`

#### Scenario: a stale hold lifts at the next tick {#coding-loop/FR-715/S2}
- **GIVEN** an active `stream:core` hold placed at share 1.0 whose window, re-read, holds no own park
- **WHEN** the watch ticks
- **THEN** the hold is lifted and a `hold_lifted` row names share 0.0

#### Scenario: too few own parks read no share {#coding-loop/FR-715/S3}
- **GIVEN** a stream whose window holds two own parks and one converged run
- **WHEN** the breaker reads it with `park_min` 3
- **THEN** no share is read and the stream is not held

#### Scenario: harness parks at a share of 0.9 hold nothing {#coding-loop/FR-715/S4}
- **GIVEN** stream `core` whose last ten runs are nine parks recorded with cause `harness` (a gate that named no step, a slot with no dependencies, a build race) and one converged run, an active `stream:core` hold placed at share 0.9, and the host's load per core under `load_per_core`
- **WHEN** the breaker reads the window with `park_ceiling` 0.3 and the watch ticks
- **THEN** no share is read, the hold is lifted with a `hold_lifted` row naming share 0.0, and the nine parks are counted only by the `host:<host>:harness` item of `coding-loop/FR-716`

### Requirement: `coding-loop/FR-716` - a park the agent did not cause reaches its owner, not a hold

A park with cause `host` or `harness` SHALL open, or update, one steward
item keyed `host:<host>:<class>` that names the parks, their changes and
the streams they touched, and the steward SHALL close it when its host
check reads the host healthy. A park with cause `dependency` SHALL queue
its task as `coding-loop/FR-713` says, and one with cause `person` SHALL
keep its ask. None of these parks SHALL place a stream or change hold.

#### Scenario: host parks across streams open one item {#coding-loop/FR-716/S1}
- **GIVEN** host parks of class `load` on dev1 in six streams within one hour
- **WHEN** the steward passes twice
- **THEN** one item keyed `host:dev1:load` lists the six streams, and no stream hold is placed

#### Scenario: the item closes on a healthy host {#coding-loop/FR-716/S2}
- **GIVEN** the open item of `coding-loop/FR-716/S1`
- **WHEN** the steward's host check reads the load per core under `load_per_core` for 10 minutes
- **THEN** the item is closed with the value read
