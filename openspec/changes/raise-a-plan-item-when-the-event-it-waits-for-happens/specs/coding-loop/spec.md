## ADDED Requirements

### Requirement: `coding-loop/FR-910` - a plan entry may be due on an event, and the steward raises it when the event happens

`mix lagrange.loop ledger put plan KEY TEXT` SHALL take `--due-on EVENT` with EVENT one of the events of `coding-loop/FR-906`, and `--brief PATH --host HOST --model MODEL` naming the lane the entry starts; an EVENT that does not parse SHALL be refused with exit 2. Under a grant of kind `plan_raise` (`coding-loop/FR-904`), each steward pass SHALL read every open plan entry with an event and, for each whose event happened, move it to state `raised` and open one item keyed `plan:KEY` for the orchestrator naming the event and the value read. An entry that names a brief SHALL then be started by the steward's lane start only when a grant covers `lane_start`, and its item SHALL say whether it started. A raised entry SHALL NOT be raised again. An entry whose event names a ref, change or lane that does not exist SHALL be named in the steward's daily digest.

#### Scenario: a landed dependency raises its plan entry {#coding-loop/FR-910/S1}
- **GIVEN** a grant covering `plan_raise`, a plan entry `rs13` due on `archived:c08`, and a base on which change `c08` is archived
- **WHEN** the steward pass runs twice
- **THEN** `rs13` is `raised` and one item `plan:rs13` names `archived:c08`, and the second pass opens no second item

#### Scenario: a brief starts only under a lane start grant {#coding-loop/FR-910/S2}
- **GIVEN** the entry of S1 with `--brief b.txt --host dev1 --model opus` and a grant covering `plan_raise` only
- **WHEN** the steward pass runs
- **THEN** the recording lane start sees no call, and the item says the lane did not start for want of a `lane_start` grant

#### Scenario: an unknown change is named in the digest {#coding-loop/FR-910/S3}
- **GIVEN** a plan entry due on `archived:no-such-change`
- **WHEN** the daily digest is written
- **THEN** it names the entry and `no-such-change`, and the entry stays open
