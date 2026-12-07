## ADDED Requirements

### Requirement: `coding-loop/FR-2230` - a failed proof of main keeps one repair item per sha

Each watch tick SHALL read the proof markers of the mirror the checkout's `origin` names: `lagrange-green-failed` (`deployment/FR-258`) and, when it is absent, a `<sha><TAB>failed <log>` row of `lagrange-green-full` (`deployment/FR-295`). For a recorded failure it SHALL keep one open `main_repair` item keyed `main-repair:SHA`, holding the sha, the log as its evidence and the time main turned red. An open repair item of another sha SHALL be closed with one `main_repair_superseded` event naming the newer sha, and the new item SHALL keep the older item's time main turned red. A tick that finds no recorded failure SHALL close every open repair item with one `main_repair_green` event each.

#### Scenario: a failed proof opens one item with its log {#coding-loop/FR-2230/S1}
- **GIVEN** a mirror whose `lagrange-green-failed` holds `abc123def4567890` and `/srv/prepush/x.log`
- **WHEN** the watch ticks twice
- **THEN** one open item `main-repair:abc123def4567890` names the log, and one repair session was started

#### Scenario: a failed whole proof row counts without the marker {#coding-loop/FR-2230/S2}
- **GIVEN** a mirror with no `lagrange-green-failed` and a `lagrange-green-full` row `fee1234567890<TAB>failed /srv/full.log`
- **WHEN** the watch ticks, and ticks again after the row says `passed`
- **THEN** the first tick opens the item with `/srv/full.log` and the second closes it

#### Scenario: a newer failing sha supersedes the item {#coding-loop/FR-2230/S3}
- **GIVEN** an open item of `aaa111` opened at 08:00 and a live repair session of it
- **WHEN** the marker names `bbb222` and the watch ticks at 09:00
- **THEN** the only open item is `main-repair:bbb222` with the time of 08:00, one `main_repair_superseded` event names `aaa111` and `bbb222`, and no second session starts while the first is live

#### Scenario: a green proof closes the item {#coding-loop/FR-2230/S4}
- **GIVEN** an open item of `abc123`
- **WHEN** the marker is removed and the watch ticks
- **THEN** no repair item is open and one `main_repair_green` event names `main-repair:abc123`

### Requirement: `coding-loop/FR-2231` - a repair item runs as a normal loop session

For an open repair item with no live repair session, the watch SHALL start one loop session of a generated change `repair-main-SHORT-N` (SHORT the sha's first 9 characters, N the item's session count plus one) from the branch `repair/repair-main-SHORT-N`. The branch SHALL be the base head and one commit, made without running a hook, of `openspec/changes/repair-main-SHORT-N/` holding an approved change with `skip_specs: true` and one open task that names the sha, the log and its last 40 lines, and says never to skip, quarantine or exclude a test and never to raise a timeout; the commit SHALL carry `Approved-By: runner` and `Approval-Rule: coding-loop/FR-2231`. The session SHALL be started as `Lagrange.Loop.Watch.run_unit/3` starts a change, so it runs with the loop's accounts pool, limits, gates and landing. At most one repair session SHALL be live per repository. A session whose loop converged SHALL start no other for its sha. Once two sessions of the item ended with another outcome, the watch SHALL start none for that sha and SHALL say so on the item. A start that fails SHALL be named on the item and tried on the next tick. A run continued from a named branch SHALL validate its change in that branch's tree before its first turn.

#### Scenario: the session's branch holds the approved repair change {#coding-loop/FR-2231/S1}
- **GIVEN** a base head and a proof log of 60 lines
- **WHEN** the branch of `repair-main-abc123-1` is prepared
- **THEN** its parent is the base head, the checkout is clean, its `tasks.md` holds one open task with the rule and the log's last lines, its metadata is approved, and its commit names `Approval-Rule: coding-loop/FR-2231`

#### Scenario: a landed session ends the starts, two unlanded sessions stop them {#coding-loop/FR-2231/S2}
- **GIVEN** a repair session whose loop converged, and for a newer sha two sessions that ended `waiting` and `failed`
- **WHEN** the watch ticks after each
- **THEN** the converged one starts no other, the second sha's sessions are `repair-main-def456-1` and `-2`, and the next tick starts none and records 2 failures

#### Scenario: a failed start is named and tried again {#coding-loop/FR-2231/S3}
- **GIVEN** a red marker and a start that fails with `no units`
- **WHEN** the watch ticks, then ticks with a start that works
- **THEN** the item names that the session did not start, and the second tick starts `repair-main-abc123-1`

#### Scenario: a change only the branch holds passes the preflight {#coding-loop/FR-2231/S4}
- **GIVEN** a change `r` that only the branch `repair/r` holds
- **WHEN** the runner runs `r` from that branch
- **THEN** the preflight validates `r` in a tree that holds it

### Requirement: `coding-loop/FR-2232` - the health pass alerts on a late or failed repair

The health pass (`coding-loop/FR-1616`) SHALL find, for each open `main_repair` item on the machine, `main-repair:red:REPO` when main has been red since the item's time for `loop: [health: [red_minutes:]]` (default 120) or longer, naming the time, the sha and the sessions, and `main-repair:failed:REPO` when two of its sessions ended unlanded, naming them. With `red_minutes: nil` it SHALL find no `main-repair:red:` finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`, resolved when the item closes.

#### Scenario: a late and a failed repair alert, a green main resolves both {#coding-loop/FR-2232/S1}
- **GIVEN** a repair item opened at 08:00 with `red_minutes: 120`
- **WHEN** the pass runs at 09:59 and at 10:00, then after two unlanded sessions, then after the marker is removed and the watch ticked
- **THEN** 09:59 finds no `main-repair:red:` alert, 10:00 opens it, the next pass opens `main-repair:failed:`, and the last pass resolves both
