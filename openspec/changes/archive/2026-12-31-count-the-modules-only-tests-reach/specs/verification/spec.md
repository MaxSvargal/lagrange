## ADDED Requirements

### Requirement: `verification/FR-12281` - the modules only tests reach stay under a ceiling

`Gatehouse.Unwired` SHALL count the compiled modules with a source in `lib/` that no other such module calls or names as a value, and SHALL fail when they outnumber the integer in the file `unwired: [ceiling:]` names, a missing file reading 0. A module of test support SHALL NOT count as a caller. A Mix task, the `Application` module, a protocol implementation and a module that defines a macro SHALL NOT count, nor SHALL a module `unwired: [discovery:]` covers: a string is a glob of source paths, an atom a behaviour the module declares or an attribute it persists. The finding SHALL name each counted module with its file, those whose file the branch changed first. When no compiled module is read, the check SHALL say so and fail nothing.

#### Scenario: only a test calls it {#verification/FR-12281/S1}
- **GIVEN** a compiled sample app with one module that only test support calls, modules another one calls or names, and the ceiling 0
- **WHEN** the check runs
- **THEN** one finding names that module alone, and with the ceiling 1 there is none

#### Scenario: a place of discovery {#verification/FR-12281/S2}
- **GIVEN** the same app with a module that registers itself by a persisted attribute, and the ceiling 1
- **WHEN** the check runs without `discovery:`, with the attribute, and with a glob of its folder
- **THEN** only the first run has a finding, which names that module

#### Scenario: nothing compiled {#verification/FR-12281/S3}
- **GIVEN** a project with no compiled module
- **WHEN** the check runs
- **THEN** it reports that it read none, and the step passes
