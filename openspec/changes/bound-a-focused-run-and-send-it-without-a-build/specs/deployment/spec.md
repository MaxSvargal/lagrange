## ADDED Requirements

### Requirement: `deployment/FR-599` - a focused run and a compile take a bounded share of the host

`lagrange-lane-gate` SHALL start a `test:` or `compile` gate with
`ELIXIR_ERL_OPTIONS` holding `+S N:N`, where N is `LANE_GATE_FOCUSED_CORES`
(default 4) and at least 2, unless that variable already holds `+S`. It
SHALL start a `compile` gate with `MIX_ENV=test`. A `precommit`,
`prepush`, `step:` or `precommit-step:` gate SHALL be started as before.

#### Scenario: a focused test is bounded {#deployment/FR-599/S1}
- **GIVEN** a repository with `LANE_GATE_FOCUSED_CORES=4`
- **WHEN** a bundle is sent with gate `test:packages/p/test/a_test.exs`
- **THEN** the stub `mix test` saw `ELIXIR_ERL_OPTIONS` holding `+S 4:4`

#### Scenario: a compile is bounded and in the test environment {#deployment/FR-599/S2}
- **GIVEN** the repository of S1
- **WHEN** a bundle is sent with gate `compile`
- **THEN** the stub `mix compile` saw `MIX_ENV=test` and `+S 4:4`

#### Scenario: a precommit is not bounded {#deployment/FR-599/S3}
- **GIVEN** the repository of S1
- **WHEN** a bundle is sent with gate `precommit`
- **THEN** the stub `mix precommit` saw no `+S`

### Requirement: `deployment/FR-600` - focused runs take seats of their own

When `LANE_GATE_FOCUSED_SEATS` is over 0, a `test:` or `compile` gate SHALL
take one of that many focused seats and no other gate SHALL take one; every
focused seat held SHALL end the entry with exit 75 naming the holders, and
SHALL start nothing. When it is 0, those gates SHALL take the seats a
precommit takes, as before. The `loop_host` role SHALL write the setting
from `lagrange_loop_lane_gate_focused_seats` (default 0) and SHALL clone
each focused seat as it clones the others.

#### Scenario: a focused run leaves the precommit seats free {#deployment/FR-600/S1}
- **GIVEN** one precommit seat held, one free, and `LANE_GATE_FOCUSED_SEATS=1`
- **WHEN** a bundle is sent with gate `test:packages/p/test/a_test.exs`
- **THEN** the run is on the focused seat and the free precommit seat stays free

#### Scenario: full focused seats refuse {#deployment/FR-600/S2}
- **GIVEN** `LANE_GATE_FOCUSED_SEATS=1` and that seat held by a live run
- **WHEN** a second bundle is sent with gate `compile`
- **THEN** the entry exits 75 naming the holder and ran no `mix`

#### Scenario: zero keeps today's seats {#deployment/FR-600/S3}
- **GIVEN** `LANE_GATE_FOCUSED_SEATS=0` and a free precommit seat
- **WHEN** a bundle is sent with gate `compile`
- **THEN** the run is on that seat

### Requirement: `deployment/FR-601` - a run on a focused seat is admitted by its own cores

A `test:` or `compile` gate that takes a focused seat SHALL be started when
the host's idle cores, the cores less the one-minute load, are at least
`LANE_GATE_FOCUSED_CORES`, and SHALL otherwise exit 75 naming the idle cores
and the cores needed, starting nothing. The precommit floor SHALL NOT apply
to it.

#### Scenario: below the floor, above its cores {#deployment/FR-601/S1}
- **GIVEN** a focused seat free, a floor of 10, focused cores of 4, and 6 idle cores
- **WHEN** a bundle is sent with gate `test:packages/p/test/a_test.exs`
- **THEN** the run starts

#### Scenario: below its own cores {#deployment/FR-601/S2}
- **GIVEN** the seat of S1 and 3 idle cores
- **WHEN** the bundle is sent
- **THEN** the entry exits 75 with `3 idle cores, 4 needed` and ran no `mix`
