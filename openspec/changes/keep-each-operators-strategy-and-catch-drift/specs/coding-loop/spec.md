## ADDED Requirements

### Requirement: `coding-loop/FR-2043` - the orchestrator is the operator's window and needs no tool

Each product SHALL have one orchestrator through which its operator sets work and which manages the product's autonomous loop. The orchestrator's cycle, the digest (`coding-loop/FR-2041`), the drift check (`coding-loop/FR-2046`) and the fleet read (`coding-loop/FR-2047`) SHALL run the same when the operator has no tool configured. A message from an operator's tool SHALL name the tool and the operator it acts for. The orchestrator SHALL act on it only where that operator's standing grants cover it, and SHALL put anything else to the operator in the next batch with the tool's recommendation. A tool SHALL NOT grant, SHALL NOT loosen a guard, and SHALL NOT act on an item of the grants' not-granted list.

#### Scenario: no tool configured {#coding-loop/FR-2043/S1}
- **GIVEN** an operator with no tool and a product with runnable changes
- **WHEN** a window closes
- **THEN** the `vitals` entry, the drift figures and the digest are written as for an operator with a tool, and no item asks for a tool

#### Scenario: a tool asks for what no grant covers {#coding-loop/FR-2043/S2}
- **GIVEN** a direction from the operator's strategist to deploy to production
- **WHEN** the orchestrator reads it
- **THEN** the orchestrator refuses it with the reason "no grant", the operator's next batch holds it with the strategist's recommendation, and nothing is deployed

### Requirement: `coding-loop/FR-2044` - a strategy record per operator

`mix lagrange.loop strategy set|show [--operator NAME]` SHALL keep a `strategy` ledger entry per operator holding the goals (each with metric, target and date), the priority order of the operator's products and streams, and the current bets (each with its expected effect and a kill criterion). The entry SHALL be written by the operator through the orchestrator or by the operator's tool, SHALL name its author, and each revision SHALL cite the figures it read. Two operators' strategies SHALL be kept apart; when their priorities conflict on one product, the conflict SHALL go to that product's owner as one question.

#### Scenario: the operator sets a goal through the orchestrator {#coding-loop/FR-2044/S1}
- **GIVEN** an operator message "green base within 2 hours of each landing by 12-15"
- **WHEN** the orchestrator records it
- **THEN** a `strategy` revision by the operator holds that goal with its metric, target and date, and `strategy show` prints it

#### Scenario: two operators disagree on one product {#coding-loop/FR-2044/S2}
- **GIVEN** two operators whose strategies put different streams of one product first
- **WHEN** the second revision is written
- **THEN** both revisions are kept, and the product owner's next batch holds one question naming both priorities

### Requirement: `coding-loop/FR-2045` - a strategic task is a direction with a done criterion

A direction SHALL be an inbox item of kind `direction` from an operator or the operator's tool to one orchestrator, holding a decision, one line of reason, a done criterion, the evidence to return and the metric it expects to move. The orchestrator SHALL close it with that evidence, or refuse it with a reason. A direction open for a window with no answer SHALL raise a health item naming the direction and its addressee.

#### Scenario: an unanswered direction {#coding-loop/FR-2045/S1}
- **GIVEN** a direction to the RESHER orchestrator opened 70 minutes ago with no answer
- **WHEN** the health pass runs
- **THEN** a health item names the direction and its addressee

#### Scenario: a direction closed with evidence {#coding-loop/FR-2045/S2}
- **GIVEN** a direction "split prepush into parallel lanes, done when the median prepush is under 40 minutes"
- **WHEN** the orchestrator closes it
- **THEN** the closing entry holds the median it read and the runs it read it from

### Requirement: `coding-loop/FR-2046` - the loop checks the work against the strategy

The watch SHALL, once per window and with no model call, record for each product: the share of started and runnable changes linked to no goal of the operator's strategy, the goals whose metric moved away from its target over the window, and the plan items past due. The digest SHALL show these figures. When the unlinked share passes a third, or a goal is off target for two windows, the watch SHALL open one orchestrator item `drift: FIGURE, GOAL`. The orchestrator SHALL answer it in this order and stop at the first step that holds: correct its own plan; then, when the item stays open for another window, put a question to the operator. It SHALL hold drifting work only when a standing grant of the operator allows a hold.

#### Scenario: work drifts from the goals {#coding-loop/FR-2046/S1}
- **GIVEN** 6 started or runnable changes, 3 of them linked to no goal
- **WHEN** the window closes
- **THEN** the digest shows an unlinked share of one half, and one `drift` item names that figure

#### Scenario: drift with no correction reaches the operator {#coding-loop/FR-2046/S2}
- **GIVEN** a `drift` item open for two windows after the orchestrator rewrote its plan
- **WHEN** the next window closes
- **THEN** the operator's next batch holds a question naming the goal and the figure, and no work is held without a grant

### Requirement: `coding-loop/FR-2047` - one read of an operator's products

`mix lagrange.loop fleet [--operator NAME] [--json]` SHALL return one row per product of the operator on each loop host of the fleet file (`deployment/FR-478`). Each row SHALL hold the product's digest, its forecast (`coding-loop/FR-934`), its open health items, its drift figures, its last waste and weekly figures, and the operator's open decisions. A host that does not answer SHALL give a row naming the host and the error, and the read SHALL still exit 0 with every other row.

#### Scenario: one host is down {#coding-loop/FR-2047/S1}
- **GIVEN** a fleet file with two loop hosts serving four products, one host unreachable
- **WHEN** `fleet --json` runs
- **THEN** it exits 0 with full rows for the reachable host's products and one row per product of the other host naming it unreachable

### Requirement: `coding-loop/FR-2048` - directions and bets are scored

Each direction and each strategy bet SHALL record its predicted effect on a named metric. The weekly report SHALL show, per author (an operator or a named tool), the share of predictions whose effect held and the directions the operator reverted.

#### Scenario: a week of predictions {#coding-loop/FR-2048/S1}
- **GIVEN** a week with 10 directions by the operator's strategist, 6 of whose predicted effects held, and one the operator reverted
- **WHEN** the weekly report runs
- **THEN** the strategist's row shows a hit rate of 60% and one reverted direction
