## ADDED Requirements

### Requirement: `sandbox/FR-1586` — a candidate slot is seeded with the builds a publish compiles into, and never more

The seed of a candidate slot SHALL copy `deps` and, from `_build`, only the envs `dev` and `prod`, each when it exists in the serving slot. It SHALL NOT copy `_build/test`, `_build/published` or any other `_build/<env>`. A copy that fails SHALL leave the publish going: the script still exits 0 and the build compiles what is missing.

#### Scenario: a seed holds the compiling envs and no others {#sandbox/FR-1586/S1}
- **GIVEN** a serving slot whose `_build` holds `dev`, `prod`, `test` and `published`, and a `deps` directory
- **WHEN** the `:reload` seed runs into an empty slot
- **THEN** the slot holds `deps`, `_build/dev` and `_build/prod`, and no `_build/test` and no `_build/published`

#### Scenario: an absent env is skipped {#sandbox/FR-1586/S2}
- **GIVEN** a serving slot whose `_build` holds only `dev`
- **WHEN** the `:reload` seed runs
- **THEN** the slot holds `_build/dev` and `deps`, and the script exits 0

#### Scenario: a failed copy is a slower compile {#sandbox/FR-1586/S3}
- **GIVEN** a serving slot whose `deps` cannot be read
- **WHEN** the seed runs
- **THEN** the script exits 0 and `Candidate.seed/4` is not called a failure of the publish
