## ADDED Requirements

### Requirement: `coding-loop/FR-2043` - the strategist answers an orchestrator's ask only under a standing grant

The strategist SHALL answer an orchestrator's open ask only when a standing grant of the person covers it, and SHALL write a `decision` entry by `strategist` that quotes the grant and holds the decision, one line of reason, a done criterion and the evidence to return. An ask no grant covers SHALL stay open and go to the person in the next batch with the strategist's recommendation. The strategist SHALL NOT grant, SHALL NOT loosen a guard, and SHALL NOT act on an item of the grants' not-granted list. Each message it sends SHALL name the strategist as its author.

#### Scenario: a granted ask is answered {#coding-loop/FR-2043/S1}
- **GIVEN** an orchestrator ask to approve a tooling draft, and a standing grant covering tooling drafts
- **WHEN** the strategist's pass runs
- **THEN** the ask is answered, and a `decision` entry by `strategist` quotes the grant and holds the reason, the done criterion and the evidence asked for

#### Scenario: an ask outside the grants goes to the person {#coding-loop/FR-2043/S2}
- **GIVEN** an orchestrator ask to deploy to production
- **WHEN** the strategist's pass runs
- **THEN** the ask stays open, the person's next batch holds it with the strategist's recommendation, and no `decision` entry is written

### Requirement: `coding-loop/FR-2044` - the strategist wakes on a clock and on its triggers

The strategist SHALL run one pass per window (default 60 minutes) and one pass on each trigger: a red base, a host idle behind asks (`coding-loop/FR-431`), a wait past the median of its kind, a repeated directive (`coding-loop/FR-2042`), a health item, or an orchestrator with no ledger entry for a window. Each pass SHALL append one `strategy_pass` entry naming its trigger, the records it read and the actions it took. After a compaction of its session, its first call SHALL read the newest `strategy` entry and its open directions before any other act.

#### Scenario: a red base wakes it between windows {#coding-loop/FR-2044/S1}
- **GIVEN** the last pass 20 minutes ago and a base that turns red
- **WHEN** the red verdict is recorded
- **THEN** a pass runs, and its `strategy_pass` entry names the red base as its trigger

#### Scenario: a silent orchestrator is a trigger {#coding-loop/FR-2044/S2}
- **GIVEN** an orchestrator with no ledger entry for 60 minutes while its product has runnable changes
- **WHEN** the strategist's monitor ticks
- **THEN** a pass runs naming that orchestrator as the trigger

### Requirement: `coding-loop/FR-2045` - one read of the whole fleet

`mix lagrange.loop fleet [--json]` SHALL return one row per product on each loop host of the fleet file (`deployment/FR-478`). Each row SHALL hold the product's digest (`coding-loop/FR-2041`), its forecast (`coding-loop/FR-934`), its open health items, its last waste and weekly figures, and the person's open decisions. A host that does not answer SHALL give a row naming the host and the error, and the read SHALL still exit 0 with every other row.

#### Scenario: one host is down {#coding-loop/FR-2045/S1}
- **GIVEN** a fleet file with two loop hosts serving four products, one host unreachable
- **WHEN** `fleet --json` runs
- **THEN** it exits 0 with full rows for the reachable host's products and one row per product of the other host naming it unreachable

### Requirement: `coding-loop/FR-2046` - a strategy record the strategist keeps

The strategist SHALL keep a `strategy` ledger entry holding the goals (each with metric, target and date), the priority order of streams across products, and the current bets (each with its expected effect and a kill criterion). It SHALL write a new revision at most once a day unless a goal is off target, and each revision SHALL cite the figures it read. A goal off target for two windows SHALL make the next pass write a revision or put a question to the person.

#### Scenario: a goal off target forces a revision {#coding-loop/FR-2046/S1}
- **GIVEN** a goal "green base within 2 hours of each landing" missed in two consecutive windows
- **WHEN** the next pass runs
- **THEN** a new `strategy` revision changes that goal's bets or priority citing the missed figures, or the person's batch holds a question about it

### Requirement: `coding-loop/FR-2047` - a direction to an orchestrator is an inbox item with a done criterion

A direction SHALL be an inbox item of kind `direction` addressed to one orchestrator and holding a decision, one line of reason, a done criterion, the evidence to return and the metric it expects to move. The orchestrator SHALL close it with that evidence, or refuse it with a reason. A direction open for a window with no answer SHALL raise a health item. When two orchestrators' open work names the same cause, the strategist SHALL send one direction naming the owner to both.

#### Scenario: an unanswered direction {#coding-loop/FR-2047/S1}
- **GIVEN** a direction to the RESHER orchestrator opened 70 minutes ago with no answer
- **WHEN** the health pass runs
- **THEN** a health item names the direction and its addressee

#### Scenario: two orchestrators on one cause {#coding-loop/FR-2047/S2}
- **GIVEN** the Lagrange and Axonn orchestrators each holding an open item about the same slow check step
- **WHEN** the strategist's pass runs
- **THEN** both receive one direction naming the same owner orchestrator for that cause

### Requirement: `coding-loop/FR-2048` - a mistake seen twice becomes a lesson everywhere and a draft

When one mistake shape shows twice, within one orchestrator or across two, the strategist SHALL write a lesson row in each product it touches and SHALL open or extend a draft that encodes the rule as a check, a steward policy entry or a skill edit. The shapes come from lesson repeats, reviewer findings, the person's corrections and waste classes. A lesson written for one product SHALL reach every other product's operations doc in the same pass.

#### Scenario: a mistake in two products {#coding-loop/FR-2048/S1}
- **GIVEN** reviewer findings in Lagrange and in RESHER that a lane ran a whole suite where one package's suite sufficed
- **WHEN** the strategist's pass runs
- **THEN** each product holds a lesson row naming the shape, every product's operations doc names it, and one draft encodes it as a check or a policy entry

### Requirement: `coding-loop/FR-2049` - the strategist's predictions are scored

Each direction and each strategy bet SHALL record its predicted effect on a named metric. The weekly report SHALL show, per week, the share of predictions whose effect held, the directions the person reverted, and the person's routine messages to orchestrators per day. When the share is below half for two weeks running, the strategist SHALL put its method to the person in the next batch.

#### Scenario: a week of predictions {#coding-loop/FR-2049/S1}
- **GIVEN** a week with 10 directions, 6 of whose predicted effects held, and one direction the person reverted
- **WHEN** the weekly report runs
- **THEN** it shows a hit rate of 60%, one reverted direction, and the routine message count per day
