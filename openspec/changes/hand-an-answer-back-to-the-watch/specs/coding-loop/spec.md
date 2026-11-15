## ADDED Requirements

### Requirement: `coding-loop/FR-461` - an answer records the decision and returns

`mix lagrange.loop answer RUN TEXT`, `decide ID ANSWER` on a run's ask and the chat's answer tool SHALL record the decision of the run's ask (text, person, surface and time) under the item's lock, as `coding-loop/FR-206` says, and SHALL return without starting the run. The run SHALL stay `waiting` and the item SHALL stay open and decided until the run's delivery ends. The command SHALL print `run ID: answer recorded; the watch resumes it` and exit 0. When no watch is live, it SHALL also print that the answer is kept and the command that starts the watch, and SHALL NOT refuse. A later answer to the same ask SHALL be refused naming the first, as `coding-loop/FR-014` says.

#### Scenario: an answer returns at once {#coding-loop/FR-461/S1}
- **GIVEN** a run waiting on its ask and an agent CLI that would run for ten minutes
- **WHEN** `answer RUN TEXT` runs
- **THEN** it exits 0 within seconds printing `answer recorded`, the agent CLI was not started, the run is `waiting`, and its item holds the decision and the text

#### Scenario: no watch is live {#coding-loop/FR-461/S2}
- **GIVEN** the same run and no live watch
- **WHEN** `answer RUN TEXT` runs
- **THEN** it exits 0, records the decision, and prints that the answer is kept and names `mix lagrange.loop watch`

#### Scenario: a second answer is refused {#coding-loop/FR-461/S3}
- **GIVEN** the recorded answer of S1
- **WHEN** another person answers the same run
- **THEN** the second is refused naming the first answer's person and time, and the stored text is the first one

### Requirement: `coding-loop/FR-462` - the watch resumes an answered run under the slice and the limits

Each tick of the watch SHALL deliver the recorded answer of each waiting run, oldest decision first, in a transient user unit in `lagrange-runs.slice`, within the room the limit of loops leaves after the live loops and the live deliveries, and each delivery SHALL take a turn slot as every turn does. A delivery that ends with the run still waiting on its ask, as `coding-loop/FR-250` names, SHALL keep the answer and be tried again on a later tick; after the third failure the watch SHALL clear the decision and reopen the ask as an item that names the fault. No agent process of a delivery SHALL run outside the slice.

#### Scenario: deliveries wait for room {#coding-loop/FR-462/S1}
- **GIVEN** a limit of 2 loops, 5 waiting runs with recorded answers and no live loop
- **WHEN** the watch ticks, and again after one delivery ends
- **THEN** the first tick starts 2 units in order of decision time, the later tick starts the third, and at no time are more than 2 deliveries live

#### Scenario: the unit is in the slice {#coding-loop/FR-462/S2}
- **GIVEN** a recorded answer and a fake `systemd-run`
- **WHEN** the watch ticks
- **THEN** the recorded call names `--slice lagrange-runs.slice` and `mix lagrange.loop deliver RUN`, and no other process was started for the run

#### Scenario: a failed delivery is retried, then asked again {#coding-loop/FR-462/S3}
- **GIVEN** a recorded answer whose delivery ends three times with the run still waiting
- **WHEN** the watch ticks four times
- **THEN** the first three ticks start a delivery each, the answer stays recorded between them, and after the third failure the decision is cleared and an item names the fault

#### Scenario: a restart loses nothing {#coding-loop/FR-462/S4}
- **GIVEN** a recorded answer and a watch stopped before it delivered
- **WHEN** a new watch ticks
- **THEN** it delivers the answer and the agent receives the recorded text

### Requirement: `coding-loop/FR-463` - several runs take one answer

`mix lagrange.loop answer --runs ID,ID,... TEXT` SHALL record the decision of each named run in the order given and print one line per run: recorded, already applied, or refused with its reason. A refused run SHALL NOT stop the others. The command SHALL exit 0 when every run was recorded or already applied, else 1 after trying every run. An empty list SHALL be a usage error.

#### Scenario: one refused run does not stop the batch {#coding-loop/FR-463/S1}
- **GIVEN** runs A and C waiting and run B that is not waiting
- **WHEN** `answer --runs A,B,C TEXT` runs
- **THEN** A and C are recorded, B is refused with its state, the command exits 1, and it printed three lines

#### Scenario: twenty-eight runs cost no agent work {#coding-loop/FR-463/S2}
- **GIVEN** 28 waiting runs and an agent CLI that records each start
- **WHEN** `answer --runs` names all 28
- **THEN** it returns with 28 recorded decisions and no agent start
