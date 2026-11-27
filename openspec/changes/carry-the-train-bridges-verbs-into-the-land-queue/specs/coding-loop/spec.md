## ADDED Requirements

### Requirement: `coding-loop/FR-962` - the land queue takes the bridge's options, supersede and priority

`mix gatehouse.land enqueue` SHALL accept `--approve "C..."`,
`--rehearse "C..."`, `--note TEXT` and `--priority loop`, store them on
the entry and print them in `status`; the train's approvals
(`coding-loop/FR-852`) SHALL include the entry's `approve` names and its
rehearsal set (`coding-loop/FR-870`) its `rehearse` names. `--rehearse`
SHALL be refused, exit 2, for a repository whose `land:` names no
rehearsal. `mix gatehouse.land supersede OLD NEW [--reason TEXT]` SHALL
replace OLD's branch and head by NEW's in OLD's place, keep its options
unless the command gives new ones, and write one `superseded` row naming
both and the reason; it SHALL refuse an OLD in the flying train, naming
the train. `mix gatehouse.land priority BRANCH loop|none` SHALL put the
entry ahead of every entry without priority, or back in its order.

#### Scenario: options ride the entry into the train {#coding-loop/FR-962/S1}
- **GIVEN** a fixture repository whose `land:` has a rehearsal, and `enqueue lane/a --approve "c1 c2" --rehearse "c3" --note "n"`
- **WHEN** `status` runs and the next train forms with the approvals stubbed
- **THEN** `status` prints the entry with `c1 c2`, `c3` and `n`, and the train's approvals list holds `c1` and `c2` and its rehearsal set `c3`

#### Scenario: supersede keeps the place {#coding-loop/FR-962/S2}
- **GIVEN** a queue `lane/a`, `lane/b`, `lane/c`
- **WHEN** `supersede lane/b lane/b2 --reason "rebuilt on main"` runs
- **THEN** the queue is `lane/a`, `lane/b2`, `lane/c`, `lane/b2` keeps `lane/b`'s options, and the land log holds one `superseded` row naming both and the reason

#### Scenario: priority moves an entry ahead {#coding-loop/FR-962/S3}
- **GIVEN** a queue `lane/a`, `lane/b`, `lane/c`
- **WHEN** `priority lane/c loop` runs, then `priority lane/c none`
- **THEN** the queue reads `lane/c`, `lane/a`, `lane/b` after the first and `lane/a`, `lane/b`, `lane/c` after the second

### Requirement: `coding-loop/FR-963` - the land queue takes over the bridge's entries once

`mix gatehouse.land import --bridge DIR` SHALL read each `DIR/queue/*.entry`
file as `KEY=VALUE` lines without running a shell, enqueue each in file
name order with its `BRANCH`, `APPROVE`, `REHEARSE`, `NOTE` and `PRIORITY`
for the repository its `REPO` names, record `imported_from` on the entry,
list each entry under `DIR/held/REASON/` as held with that reason without
queueing it, print each file it could not read, and SHALL NOT write under
DIR. An entry already imported, or whose branch is already queued, SHALL
be skipped and named. `status` SHALL print the count of bridge entries
under a configured bridge directory not imported yet.

#### Scenario: a bridge queue is imported in order, once {#coding-loop/FR-963/S1}
- **GIVEN** a fixture bridge directory with two `.entry` files for `lagrange`, one with `APPROVE='c1'`, and one held entry under `held/conflict/`
- **WHEN** `import --bridge DIR` runs twice
- **THEN** after the first run the queue holds the two branches in file order, the first with approve `c1`, the held one is listed with reason `conflict` and is not queued; the second run imports nothing; DIR's files are unchanged

#### Scenario: an unreadable entry is named, the rest import {#coding-loop/FR-963/S2}
- **GIVEN** a bridge directory with one valid entry and one entry with no `BRANCH` line
- **WHEN** `import --bridge DIR` runs
- **THEN** the valid entry is queued and the output names the other file and the missing key
