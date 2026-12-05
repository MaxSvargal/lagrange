## ADDED Requirements

### Requirement: `coding-loop/FR-2039` - the loop writes a vitals entry on a clock and on a long wait, and the orchestrator acts on it

The watch SHALL append one `vitals` ledger entry per window (default 60 minutes) and one whenever an open wait passes the median duration of its kind over the last 7 days. The entry SHALL hold the host's load per core, the free check seats, the lane cap, the figures of `metrics --autonomy`, the shapes of `ledger repeats`, the longest wait with its cause, and the runnable items that fit the idle capacity. Writing it SHALL take no model call. In the turn that reads a new `vitals` entry, the orchestrator SHALL start each runnable item it lists, and SHALL write one draft or one extended `## Evidence` for each cause it cannot act on, recording both in a `vitals_acted` entry that names the `vitals` entry.

#### Scenario: a long prepush triggers an entry with no landing {#coding-loop/FR-2039/S1}
- **GIVEN** a prepush running 3 hours against a 7-day median of 50 minutes, no landing in the window, and the host's load at 0.4 per core
- **WHEN** the watch ticks
- **THEN** a `vitals` entry names the prepush as the longest wait with its slowest step and records the idle capacity, and the orchestrator's next turn writes a `vitals_acted` entry listing the items it started or drafted

#### Scenario: a quiet window still gets an entry {#coding-loop/FR-2039/S2}
- **GIVEN** no landing and no wait past its median for 60 minutes
- **WHEN** the window closes
- **THEN** one `vitals` entry is appended for that window, with no model call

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
