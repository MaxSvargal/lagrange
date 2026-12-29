## ADDED Requirements

### Requirement: `verification/FR-9123` - an unmet dependency holds only the tasks that touch what it writes

An unmet `depends_on` dependency (`verification/FR-1293`) SHALL hold an open numbered task of the dependent only when the task names the dependency's id, an anchor of it, a path or a module in backticks that an open task of the dependency names, or a path in a directory one of them names (or the other way round), or when either side's write set is unknown: the task names no path, an open task of the dependency names no path, or the dependency has no open task. Every other open task SHALL be free. The roadmap SHALL give each change its held tasks with the dependencies holding each, and its free tasks. A change SHALL count as waiting on an unmet dependency (`verification/FR-1295`) only when it has an unmet dependency and no free task, and `--chains` SHALL print the unmet edges, how many of them hold a task, and the held tasks out of the open tasks of the changes with an unmet dependency.

#### Scenario: a task that touches nothing the dependency writes is free {#verification/FR-9123/S1}
- **GIVEN** change A with an open task adding `App.Ledger.post/2` in `lib/a/post.ex`, and B depending on A with tasks editing `lib/b/form.ex`, calling from `lib/a/post.ex`, using `App.Ledger.post/2`, wiring `lib/a/`, naming no path, and citing change A
- **WHEN** the roadmap is built
- **THEN** B's free task is 1.1 alone, 1.2 to 1.6 are held by A, and the readiness of 1.2 names A, which has not landed

#### Scenario: an unknown write set holds {#verification/FR-9123/S2}
- **GIVEN** change C whose open task names no path, and D depending on C with a task editing `lib/d/x.ex`
- **WHEN** the roadmap is built
- **THEN** D has no free task and its task 1.1 is held by C

#### Scenario: a change with a free task is not counted waiting {#verification/FR-9123/S3}
- **GIVEN** a chain of ten changes in which every third change's only task extends its predecessor's file and every other change has a task on a file of its own
- **WHEN** the chain figures are built
- **THEN** 9 of the 11 open changes have an unmet edge, 3 are waiting (27%), 3 edges hold a task, and 3 of 15 tasks are held
