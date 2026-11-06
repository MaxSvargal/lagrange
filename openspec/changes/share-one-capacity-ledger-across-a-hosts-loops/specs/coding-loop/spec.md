## ADDED Requirements

### Requirement: `coding-loop/FR-191` - every loop on a host takes a provider's lanes from one capacity ledger

When the host profile names a `ledger`, the loop SHALL read providers,
holds and weekly rows from it and SHALL take a lane by inserting a lease
in the transaction that locks the provider's row and checks its grant,
holds, free lanes and the fair order (`coding-loop/FR-192`). A `:quota`
or `:rate_limit` refusal SHALL hold the provider in the ledger for every
tenant. A lease whose heartbeat is older than the expiry SHALL NOT count
against lanes. Runs, inboxes and events SHALL stay in each loop's own
database.

#### Scenario: two loops, one lane {#coding-loop/FR-191/S1}
- **GIVEN** a provider `claude-a` with 1 lane granted to `shop` and `blog`, whose loops have their own databases and one ledger
- **WHEN** both loops try to start a turn at the same moment
- **THEN** one turn runs on `claude-a`, and the other loop waits naming `claude-a` full

#### Scenario: a limit one loop met {#coding-loop/FR-191/S2}
- **GIVEN** the loops of S1 and `claude-a` with 2 lanes
- **WHEN** `shop`'s turn is refused for `:quota` with a reset at 18:00
- **THEN** `blog`'s next turn does not start on `claude-a` before 18:00, and `blog`'s `providers` shows the hold

#### Scenario: a crashed loop {#coding-loop/FR-191/S3}
- **GIVEN** `shop`'s loop holding the only lane of `claude-a`
- **WHEN** the loop's process is killed and the expiry passes
- **THEN** `blog`'s waiting turn starts on `claude-a`

#### Scenario: a shared week {#coding-loop/FR-191/S4}
- **GIVEN** `shop` used 30% and `blog` 30% of `claude-a`'s week
- **WHEN** either loop runs `status`
- **THEN** it shows `claude-a` at 60% used, and its pace reads 60%

#### Scenario: lanes never exceeded {#coding-loop/FR-191/S5}
- **GIVEN** any number of loops taking and releasing leases on providers at once
- **WHEN** they run
- **THEN** the live leases on each provider never exceed its lanes

### Requirement: `coding-loop/FR-192` - tenants share a provider by a fair order with priority

Among the live wants that list a provider, the loop SHALL take a free
lane only for the tenant first in this order: the fewest live leases on
the provider divided by the tenant's priority, then the least of the
provider's week used by the tenant divided by its priority, then the
oldest want, then the tenant's name. Priority SHALL come from the host
repo, by default 1. A want SHALL be live only while its loop has room
under its own `lanes` and its heartbeat is fresh. A free lane SHALL NOT
stay idle while a live want lists its provider.

#### Scenario: equal priority {#coding-loop/FR-192/S1}
- **GIVEN** `claude-a` with 2 lanes, `shop` holding 1 lease on it, and `shop` and `blog` both waiting
- **WHEN** the second lane frees
- **THEN** `blog` takes it

#### Scenario: a higher priority {#coding-loop/FR-192/S2}
- **GIVEN** `claude-a` with 3 lanes, `shop` at priority 2 holding 1 lease, `blog` at priority 1 holding 1 lease, and both waiting
- **WHEN** the third lane frees
- **THEN** `shop` takes it

#### Scenario: the week breaks a tie {#coding-loop/FR-192/S3}
- **GIVEN** `shop` and `blog` holding no lease on `claude-a`, `shop` having used 20% of its week and `blog` 5%, at equal priority
- **WHEN** a lane frees
- **THEN** `blog` takes it

#### Scenario: a tenant that cannot start {#coding-loop/FR-192/S4}
- **GIVEN** `blog` first in the order but its loop's own `lanes` full, and `shop` waiting
- **WHEN** a lane of `claude-a` frees
- **THEN** `shop` takes it

#### Scenario: the order is total {#coding-loop/FR-192/S5}
- **GIVEN** any set of live wants, leases, week rows and priorities
- **WHEN** the order is computed twice
- **THEN** it is the same both times, and a lane is idle only when no live want lists its provider

### Requirement: `coding-loop/FR-193` - the orchestrator sees each tenant's share and sets its own priority within bounds

In ledger mode `providers` SHALL show, for each provider, each tenant's
live leases, week share and waiting wants by tenant name, and SHALL show
no change, run or event of another tenant. `share --priority N` SHALL
set the calling tenant's priority within the host repo's bounds and
SHALL be refused outside them, naming the bound and the host repo.
`tune PROVIDER.lanes N` SHALL set the calling tenant's cap on that
provider, up to the provider's lanes.

#### Scenario: the shares at a glance {#coding-loop/FR-193/S1}
- **GIVEN** `shop` holding 2 leases on `claude-a` and `blog` 1, `blog` waiting
- **WHEN** `shop`'s orchestrator calls `providers`
- **THEN** it reads `shop` 2, `blog` 1 and one wait of `blog`, with each week share, and no name of a `blog` change

#### Scenario: priority within bounds {#coding-loop/FR-193/S2}
- **GIVEN** `shop`'s priority bounds 1 to 3 in the host repo
- **WHEN** its orchestrator runs `share --priority 3` and then `share --priority 4`
- **THEN** the first sets priority 3 and is recorded as a run event, and the second is refused naming the bound 3 and the host repo

#### Scenario: a tenant's own cap {#coding-loop/FR-193/S3}
- **GIVEN** `claude-a` with 3 lanes
- **WHEN** `shop`'s orchestrator runs `tune claude-a.lanes 1`
- **THEN** `shop` holds at most 1 lease on `claude-a`, and `blog` may still take the other 2

### Requirement: `coding-loop/FR-194` - without the ledger no new turn starts, and joining it copies once

When the ledger does not answer, the loop SHALL start no new turn, SHALL
let running turns complete, SHALL show the ledger unreachable in
`status` with one notice in the orchestrator's inbox, and SHALL NOT fall
back to its own rows. On its first start with a `ledger`, the loop SHALL
copy its live holds and this week's rows into the ledger, and a second
start SHALL copy nothing.

#### Scenario: the ledger goes away {#coding-loop/FR-194/S1}
- **GIVEN** a loop with one turn running and a task ready
- **WHEN** the ledger stops answering
- **THEN** the running turn completes, no new turn starts, `status` names the ledger unreachable, the inbox holds one notice, and turns start again when it answers

#### Scenario: joining with a hold {#coding-loop/FR-194/S2}
- **GIVEN** a loop with its own rows holding `claude-a` until 18:00 and 40 turns this week
- **WHEN** it starts with a `ledger` for the first time, and then starts again
- **THEN** the ledger holds `claude-a` until 18:00 and the 40 turns once
