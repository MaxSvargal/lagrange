## ADDED Requirements

### Requirement: `coding-loop/FR-2168` - a per-model weekly limit holds only that model's turns

A turn ended by a rejected `rate_limit_event` whose `rateLimitType` is `seven_day_<family>`, where `<family>` is contained in the model of a configured entry, SHALL place the hold `limit:<account>@<family>` until the reported reset. That hold SHALL stop only turns whose entry's model contains `<family>`; turns on other models of the account SHALL start as before. A rejection of type `five_hour`, `seven_day` or a `seven_day_<family>` matching no configured model, and a refusal read from result text alone, SHALL hold `limit:<account>` as `coding-loop/FR-013` does. When the next ready task's entry is held, the runner SHALL start the next ready task, in its usual order, whose entry is not held, and SHALL wait only when every ready task's entry is held. The `limit_hold` event and the orchestrator notice SHALL name the family. Each reader of `limit:` holds SHALL count `limit:<account>@<family>` as a hold of that account for that family. `LimitHold.observe/2` SHALL keep the last reading of each window the events report, the per-model windows included.

#### Scenario: an opus weekly refusal leaves sonnet running {#coding-loop/FR-2168/S1}
- **GIVEN** an account with ready tasks 1.1 `deep` (opus) and 1.2 `standard` (sonnet), and a turn of 1.1 ended by a rejected `rate_limit_event` of type `seven_day_opus` resetting in two days
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>@opus` exists, no `limit:<account>` hold exists, and a turn of task 1.2 starts on sonnet

#### Scenario: the account-wide window still holds every model {#coding-loop/FR-2168/S2}
- **GIVEN** the same tasks and a turn ended by a rejected `rate_limit_event` of type `seven_day`
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>` exists and no turn starts on that account until it lifts

#### Scenario: the token report reads the family hold {#coding-loop/FR-2168/S3}
- **GIVEN** a hold `limit:<account>@opus` placed for 120 minutes
- **WHEN** `mix lagrange.loop metrics --tokens` runs
- **THEN** it reports 120 held minutes for that account under the family `opus`, and none under the account-wide line
