## ADDED Requirements

### Requirement: `coding-loop/FR-279` - a session's prompt stays inside its budget

A prompt that lists findings SHALL list at most the first 20, each on
one line of at most 300 characters, followed by the count of the rest
and the gate log that holds them. A turn that halts at the hard limit
with no tool call and a start context at or over the session budget
SHALL park its task `blocked`, with an ask that names the prompt's size
and the budget, and SHALL NOT ask for continue, split or rewrite.

#### Scenario: a start check of many findings {#coding-loop/FR-279/S1}
- **GIVEN** a start check that reports 1360 findings with a gate log
- **WHEN** the loop starts the task's session
- **THEN** the first prompt lists 20 findings, says "and 1340 more findings" and names the gate log

#### Scenario: a first prompt over the budget {#coding-loop/FR-279/S2}
- **GIVEN** a session budget of 220000 tokens
- **WHEN** the first turn halts at a start context of 223872 tokens with no tool call
- **THEN** the overflow outcome is `blocked` and the parked run's ask names 223872 and 220000 and offers no choice

### Requirement: `coding-loop/FR-280` - the watch plans a change once while its plan run waits on an answer

The watch SHALL NOT start a plan run for a change that has a plan run
parked on an answer. It SHALL list the change as waiting, with a reason
that names the parked run and the command that answers it.

#### Scenario: a parked plan run {#coding-loop/FR-280/S1}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run parked
- **WHEN** the watch ticks twice
- **THEN** neither tick plans the change, and its waiting reason names the parked run
