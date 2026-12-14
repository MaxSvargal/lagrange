## ADDED Requirements

### Requirement: `coding-loop/FR-2246` - a live stand turn is capped at the remaining budget and priced per call

Before each turn of a live stand run, the stand SHALL pass the budget less the spend so far to the agent CLI as its per-turn cost cap (`max_budget_usd`). It SHALL price each call of a turn by the model the call carries, and by the request's model when the call carries none.

#### Scenario: the cap is the remaining budget {#coding-loop/FR-2246/S1}
- **GIVEN** a live run with a budget of 2.00 USD and 0.50 USD spent
- **WHEN** its next turn starts
- **THEN** the turn's `max_budget_usd` is 1.50

#### Scenario: a subagent call is priced at its own model {#coding-loop/FR-2246/S2}
- **GIVEN** a turn whose request names one model and one of whose calls carries another
- **WHEN** the call's usage arrives
- **THEN** the call is charged at the price of the model it carries

### Requirement: `coding-loop/FR-2247` - a tuning matches any turn of its role and ends when no run matches

A run SHALL match a tuning when any turn of the tuned role read the tuned value. A tuning open longer than its window with no matching run SHALL end as reverted, restoring the old value, with the reason "no matching runs".

#### Scenario: a run whose last turn ran on another tier matches {#coding-loop/FR-2247/S1}
- **GIVEN** a tuning of `coder_model` and a run whose first turn read the tuned model and whose last turn ran on another tier
- **WHEN** the tuning is settled
- **THEN** the run counts toward the tuning

#### Scenario: a tuning with no matching runs ends {#coding-loop/FR-2247/S2}
- **GIVEN** a tuning open past its window and no run that read its value
- **WHEN** the tuning is settled
- **THEN** it ends as reverted with the old value restored and the reason "no matching runs"

### Requirement: `coding-loop/FR-2248` - a tuned model carries its own figures and settings are read once per turn

A tuned model entry SHALL take its `window`, `max_output` and `max_budget_usd` from `Lagrange.Models`, keeping the old entry's value only when the model has none. The runner SHALL read the settings once per turn.

#### Scenario: the tuned model's window replaces the old one {#coding-loop/FR-2248/S1}
- **GIVEN** a coder entry with a 200000 window and a tuning to a model with a larger window in `Lagrange.Models`
- **WHEN** the tuning is applied
- **THEN** the entry carries the tuned model's window and `max_output`

#### Scenario: a turn reads the settings once {#coding-loop/FR-2248/S2}
- **GIVEN** a turn that builds several entries
- **WHEN** the turn runs
- **THEN** the settings are read once

### Requirement: `coding-loop/FR-2249` - a gate task given an answered parked run closes that run

When a gate task is given an answered parked run, or a run of the task is running, the runner SHALL continue that run and SHALL NOT open another run for the task.

#### Scenario: the parked run is closed {#coding-loop/FR-2249/S1}
- **GIVEN** a gate task with an answered parked run
- **WHEN** the runner starts the task
- **THEN** that run ends terminal and no second run exists for the task

### Requirement: `coding-loop/FR-2250` - a gate task that runs no model is never skipped for a held family

The runner SHALL NOT skip a task for a held model family when the task runs on the runner with no model turn.

#### Scenario: a held family does not skip a gate task {#coding-loop/FR-2250/S1}
- **GIVEN** every account holds the model family of the coder entry and the next task is a gate task run by the runner
- **WHEN** the runner picks its next task
- **THEN** the gate task runs

### Requirement: `coding-loop/FR-2251` - a text limit refusal holds the family it names

When a limit refusal arrives as text only and the text names a model family, the hold SHALL be of that family. A text that names none SHALL hold the account.

#### Scenario: the family is read from the text {#coding-loop/FR-2251/S1}
- **GIVEN** a refusal text with no limit event that names a model family's weekly limit
- **WHEN** the limit is read from the events
- **THEN** its family is that family and not `nil`

### Requirement: `coding-loop/FR-2252` - the stand's stub scripts quote every path

The stand's stub scripts SHALL quote every path they hold, so a scenario directory whose path holds an apostrophe or a space runs as any other.

#### Scenario: a directory with an apostrophe runs {#coding-loop/FR-2252/S1}
- **GIVEN** a scenario directory whose path holds an apostrophe
- **WHEN** the world's preflight runs
- **THEN** `openspec validate` and the sign-in check pass
