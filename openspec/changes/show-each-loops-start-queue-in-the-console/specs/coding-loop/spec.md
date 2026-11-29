## ADDED Requirements

### Requirement: `coding-loop/FR-838` - the reporter sends each loop's start queue in the watch's order

Each tick the state reporter SHALL write one `loop.queue/REPO` subject
whose value lists every open approved change of the loop's base, in the
order the watch's own decision gives (priority, inherited priority, then
the watch's order), without a second ordering. Each entry SHALL carry
`change`, `rank` (from 1), `priority`, `inherited` (true when the priority
comes from a change waiting on it) and exactly one `state`: `startable`;
`waiting`, with `waiting_on` naming each open dependency; `held`, with
`hold` (`all`, `unprioritized`, `stream`, `change`, `limit` or `refused`),
`by` (who set it) and its text; or `claimed`, with `holder` naming the lane
or loop that holds the claim. A hold with no priority on the change SHALL
read `held` by `unprioritized`, not `startable`.

#### Scenario: the queue follows the watch's order and marks each state {#coding-loop/FR-838/S1}
- **GIVEN** approved changes `a` (priority 2), `b` (priority 1), `c` (priority 3, depends on the open change `d`) and `e` (priority 4, claimed by `lane/x`), and no hold
- **WHEN** the reporter's rows are built
- **THEN** `loop.queue/REPO` lists `b` rank 1 and `a` rank 2 as `startable`, `c` as `waiting` with `waiting_on` `d`, and `e` as `claimed` with holder `lane/x`, in the order the watch's decision returns

#### Scenario: a hold names who set it {#coding-loop/FR-838/S2}
- **GIVEN** the hold `all` set by `person` with the text `stop and redistribute load`, and the hold `unprioritized` set by `orchestrator`, and approved changes `p` (priority 1) and `q` (no priority)
- **WHEN** the reporter's rows are built
- **THEN** `p` is `held` by `all` set by `person` with that text, and `q` is `held` by `all` first and also names the `unprioritized` hold, and no entry is `startable`

#### Scenario: an inherited priority is marked {#coding-loop/FR-838/S3}
- **GIVEN** `m` (priority 1) depends on the open change `n` that has no priority of its own
- **WHEN** the reporter's rows are built
- **THEN** `n` is listed before `m` with priority 1 and `inherited` true, and `m` is `waiting` on `n`

### Requirement: `coding-loop/FR-839` - an empty start queue names its cause

When no entry of `loop.queue/REPO` is `startable`, the subject SHALL carry
`nothing_startable` with one `cause` and its `detail`, chosen in this
order: `all-hold` (the `all` hold, with who set it and its text),
`unprioritized-hold` (no change carries a priority), `stream-hold` (the
streams that hold), `no-approved-change` (no open approved change),
`every-change-waiting` (each waits on a dependency or a hold of its own)
or `every-change-claimed`. When some entry is `startable` the field SHALL
be absent.

#### Scenario: every approved change is behind the all hold {#coding-loop/FR-839/S1}
- **GIVEN** 3 approved changes and the hold `all` set by `person: stop and redistribute load`
- **WHEN** the reporter's rows are built
- **THEN** `nothing_startable` is `all-hold` with detail naming `person` and that text

#### Scenario: no approved change at all {#coding-loop/FR-839/S2}
- **GIVEN** a base whose changes are all `draft` or archived
- **WHEN** the reporter's rows are built
- **THEN** `loop.queue/REPO` has no entries and `nothing_startable` is `no-approved-change`
