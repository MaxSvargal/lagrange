## ADDED Requirements

### Requirement: `coding-loop/FR-906` - a hold may wait for an event and name what follows its lift

`mix lagrange.loop pause` SHALL take `--until-event EVENT`, where EVENT is one of `on-base:REF` (the ref's tip is an ancestor of the repository's base), `verdict:REF:green` or `verdict:REF:red` (a verdict stream row for the ref's tip with that status), `lane:NAME:done` or `lane:NAME:failed` (the lane record of `coding-loop/FR-831` with exit 0 and a `-DONE` report marker, or otherwise), `archived:CHANGE` and `item:KEY:closed`, and `--then ACT` with ACT one of `requeue BRANCH`, `resume TARGET`, `lane_start PLAN`. `pause` SHALL take the targets `--lane NAME`, `--entry BRANCH` and `--draft CHANGE`, stored as `lane:NAME`, `entry:BRANCH` and `draft:CHANGE`. An EVENT that does not parse SHALL be refused with exit 2 and no hold placed. The hold SHALL store the parsed event and act, and `status` SHALL print each event hold with its condition and the value last read.

#### Scenario: a hold waits for a lane's done marker {#coding-loop/FR-906/S1}
- **GIVEN** no hold
- **WHEN** `pause --entry lane/a --until-event lane:kitclose:done --then "requeue lane/a" --by orchestrator --reason "accept first"` runs
- **THEN** one hold with target `entry:lane/a`, event `lane:kitclose:done` and act `requeue lane/a` is stored, and `status` prints it with `unmet`

#### Scenario: an event that does not parse places nothing {#coding-loop/FR-906/S2}
- **GIVEN** no hold
- **WHEN** `pause --draft x --until-event landed-soon:x --by orchestrator` runs
- **THEN** it exits 2 naming the five event kinds, and no hold is stored

#### Scenario: an event hold needs no time or load flag {#coding-loop/FR-906/S3}
- **GIVEN** the refusal of `coding-loop/FR-444` for an orchestrator hold with no condition
- **WHEN** `pause --unprioritized --by orchestrator --until-event archived:c --reason wait` runs
- **THEN** the hold is placed with its event and no refusal

### Requirement: `coding-loop/FR-907` - the steward lifts an event hold when its event happens and acts after it only under a grant

Each steward pass SHALL read every open hold that has an event, read the event's value (the base refs, the verdict stream, the lane records, the change tree, the inbox), and lift each hold whose event happened with `lifted_by: steward`, one `hold_lifted` event naming the condition and the value read, and an audit row naming the grant of kind `hold_lift` it acted under (`coding-loop/FR-904`). With no such grant it SHALL lift nothing and name the hold in the digest. After a lift it SHALL run the hold's act only when a grant covers that act's kind; otherwise it SHALL open one item for the orchestrator naming the lifted hold and the act. An event hold open longer than 24 hours SHALL be named in the steward's daily digest with the value last read. A shadow pass (`coding-loop/FR-497`) SHALL record the lift and act it would take and change nothing.

#### Scenario: a merged train lifts its waiting entry and requeues it {#coding-loop/FR-907/S1}
- **GIVEN** an event hold `entry:lane/b` waiting for `on-base:train/t34` with act `requeue lane/b`, grants covering `hold_lift` and `requeue`, and a base that now contains the tip of `train/t34`
- **WHEN** the steward pass runs
- **THEN** the hold is lifted by `steward` with an event naming `on-base:train/t34`, `lane/b` is requeued once, and both audit rows name their grant

#### Scenario: a lift without a grant for its act opens an item {#coding-loop/FR-907/S2}
- **GIVEN** the hold of S1 and a grant covering `hold_lift` only
- **WHEN** the steward pass runs
- **THEN** the hold is lifted, nothing is requeued, and one item for the orchestrator names `entry:lane/b` and `requeue lane/b`

#### Scenario: an event not yet met keeps the hold and reaches the digest after a day {#coding-loop/FR-907/S3}
- **GIVEN** an event hold waiting for `verdict:lane/c:green`, a stream with only a red row for the tip of `lane/c`, and a clock 25 hours after the hold
- **WHEN** the steward pass runs
- **THEN** the hold stands, and the digest names it with `red` as the value read
