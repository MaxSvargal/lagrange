## ADDED Requirements

### Requirement: `testing/FR-1116` - a gate runs its read-only static steps side by side

Every static step of `mix precommit` and `mix prepush` SHALL have one class in a single table: `reads` (reads sources or the root build and writes nothing shared), `writes` (writes a build, `deps` or a shared file) or `alone` (changes the working directory, environment or Mix project stack of the gate's VM). A `reads` step SHALL start as soon as `compile`, the `alone` steps and the `writes` steps have finished and SHALL NOT wait for another `reads` step, since a writer may change the Mix project stack or the build a reader loads. A `writes` step SHALL keep its place in the chain. An `alone` step SHALL run right after `compile`, before any other static step starts. A static step with no class, or a class naming no step, SHALL fail a test. The report, its step order, the exit code and the pass record in `_build/prepush.passed` SHALL be those of a run where every step ran in list order. This refines `testing/FR-1115`, which already lets the steps its suites do not read run beside them.

#### Scenario: every static step has a class {#testing/FR-1116/S1}
- **GIVEN** the static steps of `precommit` and `prepush`
- **WHEN** the class table is compared with them
- **THEN** each step has one class and each class names a step

#### Scenario: read-only steps start together {#testing/FR-1116/S2}
- **GIVEN** a gate whose read-only steps each wait to be released
- **WHEN** the gate runs
- **THEN** every read-only step has started before any is released, each started after `compile`, the `alone` steps and every writer ended, and the writers end in list order
