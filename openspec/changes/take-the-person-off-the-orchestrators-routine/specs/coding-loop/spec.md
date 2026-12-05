## ADDED Requirements

### Requirement: `coding-loop/FR-2039` - the orchestrator's vitals pass runs on a clock and on a long wait

The orchestrator SHALL run a vitals pass once per window (default 60 minutes) and whenever an open wait passes the median duration of its kind over the last 7 days, besides the pass that follows a landing. The pass SHALL read the host's load per core, free check seats, the lane cap, `metrics --autonomy` and `ledger repeats`. In the same turn it SHALL start each runnable item that fits the free capacity, and it SHALL write one draft or one extended `## Evidence` for each cause it cannot act on. Each pass SHALL append one `vitals` ledger entry naming the longest wait and its cause, the idle capacity, what it started and what it drafted.

#### Scenario: a long prepush triggers a pass with no landing {#coding-loop/FR-2039/S1}
- **GIVEN** a prepush running 3 hours against a 7-day median of 50 minutes, no landing in the window, and the host's load at 0.4 per core
- **WHEN** the orchestrator's cycle runs
- **THEN** a `vitals` entry names the prepush as the longest wait with its slowest step, records the idle capacity, and lists the items started or drafted, before the turn ends

#### Scenario: a quiet window still runs the pass {#coding-loop/FR-2039/S2}
- **GIVEN** no landing and no wait past its median for 60 minutes
- **WHEN** the window closes
- **THEN** one `vitals` entry is appended for that window

### Requirement: `coding-loop/FR-2040` - a rolling 12-hour plan, kept unattended

The orchestrator SHALL keep `plan` items (`coding-loop/FR-876`) whose due times cover at least the next 12 hours, and SHALL rewrite them at each window. When the person has made no act (`log --person`) for one window, the session SHALL count as unattended: it SHALL keep to the plan, write no chat report without a question or a block, and record each plan change in the ledger. Any act of the person SHALL end the unattended state at once.

#### Scenario: no person act for a window {#coding-loop/FR-2040/S1}
- **GIVEN** plan items due over the next 4 hours only and no person act for 60 minutes
- **WHEN** the window closes
- **THEN** the plan holds items due over the next 12 hours, the session is unattended, and the turn ends without a report

### Requirement: `coding-loop/FR-2041` - one digest to read, a push only for a question

`mix lagrange.loop digest [--json]` SHALL print, in one block: the check-in of `coding-loop/FR-2037`, the last `vitals` entry, the open plan items, the queue of approved changes, the open changes that started and have not landed, and the estimated time to a green base and to a staging deploy, each with the record it was read from. The orchestrator SHALL send a push notification only when a turn ends with an open question or a block, with every open question batched in it.

#### Scenario: the digest answers the person's standing questions {#coding-loop/FR-2041/S1}
- **GIVEN** a running prepush, two queued changes and a `vitals` entry from 20 minutes ago
- **WHEN** `digest --json` runs
- **THEN** it holds the prepush with its elapsed and median time, both queued changes, the vitals entry, and an estimate to green naming the run it depends on

#### Scenario: no question, no push {#coding-loop/FR-2041/S2}
- **GIVEN** a turn that started two lanes and opened no question
- **WHEN** the turn ends
- **THEN** no push notification is sent

### Requirement: `coding-loop/FR-2042` - a repeated directive opens an item naming its owner change

A steering instruction from the person SHALL be recorded as a `directive` ledger entry with an owner change and a done criterion; one without an owner change SHALL get a draft in the same turn. When a new person message matches an open directive, the watch SHALL open one orchestrator item `directive repeated: N times, owner CHANGE, STATE`, and the orchestrator's answer SHALL give the owner change's state and its evidence.

#### Scenario: the same directive arrives again {#coding-loop/FR-2042/S1}
- **GIVEN** an open directive "checks never block development" owned by a change in progress with 3 of 7 tasks done
- **WHEN** the person sends the same directive again
- **THEN** an item opens naming the repeat count, the owner change and "in-progress 3/7", and no second directive entry is written

### Requirement: `coding-loop/FR-2043` - an advisor answers routine asks for many orchestrators within the grants

An advisor session MAY serve any number of orchestrators. It SHALL read each orchestrator's digest, inbox and plan, and SHALL answer an open ask only when a standing grant of the person covers it, writing a `decision` entry by `advisor` that quotes the grant. Each answer SHALL carry a decision, one line of reason, a done criterion and the evidence to return. An ask no grant covers SHALL go to the person in the next batch with a recommendation. The advisor SHALL NOT grant, SHALL NOT loosen a guard, and SHALL NOT act on an item of the grants' not-granted list. Each message it sends SHALL name the advisor as its author.

#### Scenario: a granted ask is answered {#coding-loop/FR-2043/S1}
- **GIVEN** an orchestrator ask to approve a tooling draft, and a standing grant covering tooling drafts
- **WHEN** the advisor's pass runs
- **THEN** the ask is answered, and a `decision` entry by `advisor` quotes the grant and holds the reason, the done criterion and the evidence asked for

#### Scenario: an ask outside the grants goes to the person {#coding-loop/FR-2043/S2}
- **GIVEN** an orchestrator ask to deploy to production
- **WHEN** the advisor's pass runs
- **THEN** the ask stays open, the person's next batch holds it with the advisor's recommendation, and no `decision` entry is written
