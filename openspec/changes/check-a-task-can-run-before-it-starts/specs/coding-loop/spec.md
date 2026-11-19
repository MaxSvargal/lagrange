## ADDED Requirements

### Requirement: `coding-loop/FR-567` - a run names the tasks it cannot finish on this host before it starts

Before its first task, `mix lagrange.loop run` SHALL read the definition of done of each open task and print the tasks whose oracle needs something the host lacks, with what is missing. The run SHALL then start as before.

#### Scenario: a task needing a generated app harness is named at launch {#coding-loop/FR-567/S1}
- **GIVEN** a change whose task 2.1 is done when "the rendered test exits 0", on a host with no generated app harness
- **WHEN** the operator runs `mix lagrange.loop run <change>`
- **THEN** the launch output names task 2.1 and the missing harness before the first agent turn

### Requirement: `coding-loop/FR-568` - the owner's questions are asked once, at launch

The questions the tasks named by `coding-loop/FR-567` would ask the owner SHALL be asked together when the run starts, and each answer SHALL be written into the change's `tasks.md`. A task whose question has an answer SHALL NOT be parked for that question.

#### Scenario: an answered question does not park its task {#coding-loop/FR-568/S1}
- **GIVEN** a run whose launch asked for two recorded build runs and the owner answered with their paths
- **WHEN** the run reaches the task that needs them
- **THEN** the task proceeds with the recordings and is not parked
