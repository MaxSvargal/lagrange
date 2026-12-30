## ADDED Requirements

### Requirement: `deployment/FR-12303` - a whole gate starts on the loop host only with the memory it needs

The mix of a loop host SHALL start `precommit` and `gatehouse.run` on the host itself, in the warm checkout or in the caller's tree, only while `MemAvailable` is at least `LAGRANGE_MIX_GATE_FLOOR_KB`, by default 16777216 and never less than the floor of every command. Below it the run SHALL say the memory the host has and that floor, and wait for a seat or for the memory. A command a running local gate started SHALL not be held. The `loop_host` role SHALL write the figure from `lagrange_loop_mix_gate_floor_mb`.

#### Scenario: a precommit waits where a small command runs {#deployment/FR-12303/S1}
- **GIVEN** no check host that answers and `MemAvailable` of 12 GB
- **WHEN** `mix gatehouse.run precommit` and then `mix compile` run
- **THEN** the first exits 75 after its wait with `under the floor of 16384 MB` and never runs here, and the second runs here

#### Scenario: the precommit starts once the memory is there {#deployment/FR-12303/S2}
- **GIVEN** the host of S1 with `MemAvailable` of 16 GB
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** it runs here

#### Scenario: the inventory sets the floor {#deployment/FR-12303/S3}
- **GIVEN** the host of S1 with `LAGRANGE_MIX_GATE_FLOOR_KB=0`
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** it runs here at the floor of every command
