## ADDED Requirements

### Requirement: `coding-loop/FR-952` - an empty rehearsal set is answered from the diff without a build

Before a train runs its `rehearsal_set` command it SHALL list the paths its merged tree changes against the base its gate uses and match them against the accounting paths of the `loop.rehearsal` step, read from a data file in the train's own tree that the step itself reads, without compiling that tree. When no path matches, the train SHALL take the empty set without compiling or running the command, and SHALL record the reason `the diff touches no loop accounting file` with the set. When a path matches, the train SHALL run the command as `coding-loop/FR-870` says.

#### Scenario: a diff with no accounting file gives an empty set at once {#coding-loop/FR-952/S1}
- **GIVEN** a train whose merged diff changes only `docs/x.md` and `packages/gatehouse/lib/a.ex`
- **WHEN** the train computes its rehearsal set
- **THEN** the set is empty with the recorded reason, no compile runs and the `rehearsal_set` command is not started

#### Scenario: a diff touching runner.ex runs the command {#coding-loop/FR-952/S2}
- **GIVEN** a train whose merged diff changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`
- **WHEN** the train computes its rehearsal set
- **THEN** the `rehearsal_set` command runs and its file gives the set

#### Scenario: the step and the shortcut read one list {#coding-loop/FR-952/S3}
- **GIVEN** the accounting data file with one more path added
- **WHEN** the `loop.rehearsal` step judges a diff touching only that path, and a train matches the same diff
- **THEN** the step judges the diff as touching the accounting and the train runs the command
