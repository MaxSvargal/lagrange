## ADDED Requirements

### Requirement: `coding-loop/FR-2049` - the strategist's pass

The `lagrange-strategist` skill SHALL run one pass per window (default 60 minutes) and one pass on each trigger: a red base, a host idle behind asks (`coding-loop/FR-431`), a `drift` item (`coding-loop/FR-2046`), a repeated directive (`coding-loop/FR-2042`), a health item, or an orchestrator of its operator with no ledger entry for a window. A pass SHALL read `fleet` for its operator's products and SHALL act only through the operator's interfaces: a `strategy` revision, a `direction`, or a question in the operator's batch. Each pass SHALL append one `strategy_pass` entry naming its operator, its trigger, the records it read and the actions it took. When two of the operator's orchestrators hold open work on one cause, the pass SHALL send both one direction naming the owner. After a compaction of its session, its first call SHALL read its operator's newest `strategy` entry and open directions before any other act.

#### Scenario: a red base wakes it between windows {#coding-loop/FR-2049/S1}
- **GIVEN** the last pass 20 minutes ago and a base that turns red
- **WHEN** the red verdict is recorded
- **THEN** a pass runs, and its `strategy_pass` entry names the red base as its trigger

#### Scenario: two orchestrators on one cause {#coding-loop/FR-2049/S2}
- **GIVEN** the Lagrange and Axonn orchestrators each holding an open item about the same slow check step
- **WHEN** the strategist's pass runs
- **THEN** both receive one direction naming the same owner orchestrator for that cause

#### Scenario: no strategist running {#coding-loop/FR-2049/S3}
- **GIVEN** an operator whose strategist session has stopped
- **WHEN** a `drift` item opens
- **THEN** the orchestrator answers it as `coding-loop/FR-2046` says, and no item waits on the strategist

### Requirement: `coding-loop/FR-2050` - a mistake seen twice becomes a lesson in each product and a draft

When one mistake shape shows twice, within one orchestrator or across two of its operator's products, the strategist SHALL write a lesson row in each product it touches and SHALL open or extend a draft that encodes the rule as a check, a steward policy entry or a skill edit. The shapes come from lesson repeats, reviewer findings, the operator's corrections and waste classes.

#### Scenario: a mistake in two products {#coding-loop/FR-2050/S1}
- **GIVEN** reviewer findings in Lagrange and in RESHER that a lane ran a whole suite where one package's suite sufficed
- **WHEN** the strategist's pass runs
- **THEN** each product holds a lesson row naming the shape, and one draft encodes it as a check or a policy entry
