## ADDED Requirements

### Requirement: `coding-loop/FR-2168` - a per-model weekly limit holds only that model's turns

A turn ended by a rejected `rate_limit_event` whose `rateLimitType` is `seven_day_<family>`, where `<family>` is a substring of the model of a configured entry, SHALL place the hold `limit:<account>@<family>` until the reported reset, or for the default span of `coding-loop/FR-013` when the event reports none. The family SHALL come from the event's type, not from the model of the turn it ended. That hold SHALL stop only turns whose entry's model contains `<family>`; turns on other models of the account SHALL start as before, and a turn already running SHALL not be stopped. A rejection of type `five_hour`, `seven_day` or a `seven_day_<family>` matching no configured model, and a refusal read from result text alone, SHALL hold `limit:<account>` as `coding-loop/FR-013` does.

When a picked task's entry, the escalation entry it would run on included, is held, the runner SHALL record that task and every later open task of the same change as skipped with the reason `held by limit:<account>@<family> until <time>`, as it records a `{hold:}` marker (`coding-loop/FR-430`), and SHALL go on with the picked tasks of the run's other changes. It SHALL never start a later task of a change ahead of an earlier one that is held. A change whose review entry is held SHALL wait for review the same way. When every picked task is held, the run SHALL wait as it does for an account hold. The `limit_hold` event and the orchestrator notice SHALL name the family, and the notice key SHALL be `limit:<account>@<family>:<until>`.

Each reader of `limit:` holds SHALL count `limit:<account>@<family>` as a hold of that account for that family and SHALL never read `<account>@<family>` as an account name. `LimitHold.until/1` SHALL keep returning the account-wide hold only, so `Lagrange.Loop.Accounts.take` and the session readers still hand out an account held only for a family. `LimitHold.until/2`, given an account and an entry's model, SHALL return the later of the account-wide hold and the hold of that model's family, and the runner SHALL check it before each turn. Holds of one target SHALL accumulate as they do today and every reader SHALL take the latest. `LimitHold.observe/2` SHALL keep the last reading of each window the events report, the per-model windows included, and `LimitHold.uses/0` SHALL return, per account, each window's last reading; its readers (the launch window, the state reporter, `mix lagrange.loop`) SHALL read the account-wide windows from it as before. Config load SHALL refuse an account directory whose path contains `@`.

#### Scenario: an opus weekly refusal leaves another change's sonnet task running {#coding-loop/FR-2168/S1}
- **GIVEN** a run over changes `a` and `b` on one account, where `a` has open tasks 1.1 `deep` (opus) and 1.2 `standard` (sonnet) and `b` has open task 1.1 `standard` (sonnet), and a turn of `a` 1.1 ended by a rejected `rate_limit_event` of type `seven_day_opus` resetting in two days
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>@opus` exists, no `limit:<account>` hold exists, tasks `a` 1.1 and `a` 1.2 are recorded skipped with the reason naming `limit:<account>@opus`, and a turn of `b` 1.1 starts on sonnet

#### Scenario: the account-wide window still holds every model {#coding-loop/FR-2168/S2}
- **GIVEN** the same run and a turn ended by a rejected `rate_limit_event` of type `seven_day`
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>` exists and no turn starts on that account until it lifts

#### Scenario: a family no entry uses holds the account {#coding-loop/FR-2168/S3}
- **GIVEN** entries on opus, sonnet and haiku only, and a turn ended by a rejected `rate_limit_event` of type `seven_day_fable`
- **WHEN** the runner places the hold
- **THEN** the hold is `limit:<account>`, not `limit:<account>@fable`

#### Scenario: the token report reads the family hold {#coding-loop/FR-2168/S4}
- **GIVEN** a hold `limit:<account>@opus` placed for 120 minutes
- **WHEN** `mix lagrange.loop metrics --tokens` runs
- **THEN** it reports 120 held minutes for that account under the family `opus`, none under the account-wide line, and no account row named `<account>@opus`

#### Scenario: an account held only for opus still takes a sonnet turn {#coding-loop/FR-2168/S5}
- **GIVEN** one account with a hold `limit:<account>@opus` until tomorrow and no account-wide hold
- **WHEN** `Accounts.take` runs for a `standard` turn on sonnet, and `LimitHold.until/2` is asked for that account with `opus` and with `sonnet`
- **THEN** the account is taken, `until/2` returns tomorrow for `opus` and nothing for `sonnet`, and `until/1` returns nothing
