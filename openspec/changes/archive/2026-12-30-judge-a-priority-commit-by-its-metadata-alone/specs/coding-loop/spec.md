## ADDED Requirements

### Requirement: `coding-loop/FR-791` - a loop-state commit is judged by its metadata alone

When `Gatehouse.CommitGate` judges a staged tree for `GATEHOUSE_ACTOR`
`orchestrator` and that tree differs from HEAD's tree only in
`openspec/changes/<change>/.openspec.yaml` files of open changes, and in each
only in the keys `priority`, `hold` and `hold_by`, it SHALL run no step of
the product's precommit gate. It SHALL check that each such file parses
through the product's dialect (`verification/FR-1024`) and that every other
key is unchanged, SHALL record a green `precommit` verdict on the tree whose
reason names the changes and keys, and SHALL print one line `precommit:
loop state only (priority of CHANGE); no product step runs`. A file that does
not parse SHALL refuse the commit naming the file. Any other difference, any
other actor, and `gates: [loop_state_commits: :full]` SHALL run the whole gate
as `testing/FR-1344` says. `mix lagrange.loop priority` SHALL keep committing
through the hooks (`coding-loop/FR-055`).

#### Scenario: a priority commit runs no product step {#coding-loop/FR-791/S1}
- **GIVEN** a product whose precommit gate has a step that writes a marker file when it runs, and an open change C
- **WHEN** the orchestrator runs `mix lagrange.loop priority C 3 --by orchestrator`
- **THEN** the commit is made with the trailer `Priority-Set-By: orchestrator`, the marker file does not exist, and the verdicts file holds a green row for the tree naming `priority of C`

#### Scenario: another file in the tree runs the whole gate {#coding-loop/FR-791/S2}
- **GIVEN** the product of S1 and a staged tree that changes C's `priority:` and one line of `lib/a.ex`
- **WHEN** the orchestrator commits it
- **THEN** the marker step runs

#### Scenario: another key of the metadata runs the whole gate {#coding-loop/FR-791/S3}
- **GIVEN** the product of S1 and a staged tree that changes C's `priority:` and its `status:`
- **WHEN** the orchestrator commits it
- **THEN** the marker step runs

#### Scenario: an agent's priority-only commit runs the whole gate {#coding-loop/FR-791/S4}
- **GIVEN** the product of S1 and a staged tree that changes only C's `priority:`
- **WHEN** a commit is made with `GATEHOUSE_ACTOR=agent`
- **THEN** the marker step runs

#### Scenario: broken metadata is refused {#coding-loop/FR-791/S5}
- **GIVEN** a staged tree whose only change leaves C's `.openspec.yaml` unparseable
- **WHEN** the orchestrator commits it
- **THEN** the commit is refused naming the file, and no product step runs
