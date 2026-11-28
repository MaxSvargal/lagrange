## ADDED Requirements

### Requirement: `deployment/FR-1624` - the loop_host role installs the train queue as a unit of its account

The loop_host role SHALL carry the train queue's script as `files/lagrange-trainq`, the host's `~/orch/trainq.sh` with no change of behaviour, and, when `lagrange_trainq_account` names an account, SHALL install it at `lagrange_trainq_script` with `lagrange-trainq.service`, a system unit run as that account with `HOME` its home, `TRAINQ_DIR` its `~/orch/trainq`, `WorkingDirectory` its `~/orch`, the daemon started through a login shell and `KillMode=process`, and `lagrange-trainq.timer`, which starts the service whenever it is not running. In a sandbox run (`TRAINQ_SIM`), `add` SHALL write one entry per call under the repository's queue and one `QUEUED` line, refuse a missing branch, a RESHER rehearsal and an unknown priority with exit 2; `priority` SHALL rewrite only the entry's `PRIORITY` line with its mtime kept; the hotfix with `TRAINQ_DRY=1` SHALL print its plan and change no main, and a conflicting branch SHALL exit 3 with a `HOTFIX-CONFLICT` line; `status` SHALL name each repository's slots, queue and held entries. Every event line SHALL be `UTC-TIME [resher: ]WORD TEXT`.

#### Scenario: the role renders the unit, its timer and its paths {#deployment/FR-1624/S1}
- **GIVEN** `lagrange_trainq_account: dev2` and the role's trainq and health task files
- **WHEN** the role is played on a local host
- **THEN** the installed script equals `files/lagrange-trainq` and is executable, the service runs as `dev2` with `HOME=/home/dev2`, `TRAINQ_DIR=/home/dev2/orch/trainq`, `WorkingDirectory=/home/dev2/orch`, `KillMode=process` and `daemon` as its verb, the timer starts it on `OnUnitInactiveSec=5min`, and the health service runs the queue's collector

#### Scenario: add and priority keep their entries and lines {#deployment/FR-1624/S2}
- **GIVEN** a sandbox base clone of a bare repository with branches `lane/a` and `lane/m`
- **WHEN** `add lane/a --approve "c1 c2" --priority loop`, `add lane/m --repo resher` and `priority ID none` run
- **THEN** each writes its entry under its repository's queue, the log holds `QUEUED lane/a approve=[c1 c2] rehearse=[] priority=loop`, `resher: QUEUED lane/m ...` and `PRIORITY ID none by USER`, the entry's mtime is kept, and a missing branch, a RESHER rehearsal and an unknown priority exit 2

#### Scenario: the hotfix dry run changes nothing {#deployment/FR-1624/S3}
- **GIVEN** a sandbox whose `lane/a` fast-forwards main, `lane/m` merges cleanly and `lane/c` conflicts
- **WHEN** `hotfix NAME BRANCH` runs with `TRAINQ_DRY=1` for each
- **THEN** it prints `DRY hotfix` with `by fast-forward` or `by merge`, the prepush command it would start and `would be requeued`, main of the bare repository is unchanged, and the conflict exits 3 with the one line `HOTFIX-CONFLICT NAME lane/c on SHA12`

#### Scenario: status names the slots, the queue and the events {#deployment/FR-1624/S4}
- **GIVEN** one Lagrange entry with an approval and a priority, one RESHER entry and a RESHER flight
- **WHEN** `status` runs
- **THEN** it prints `== lagrange`, `flight: none`, the entry as `lane/a [c1] priority=loop`, `== resher`, `flight: NAME` and the last event lines, and an unknown verb exits 2 with the usage

### Requirement: `deployment/FR-1625` - a collector writes the train queue's state for the health pass

`lagrange-health-trainq DIR UNIT STATEDIR` SHALL replace `DIR/trainq.txt` whole with `state STATEDIR`, `unit UNIT ACTIVESTATE`, one `repo NAME queued=N oldest=EPOCH|- flight=NAME|none next=NAME|none half=NAME|none culprit=N paused=0|1` line for Lagrange (STATEDIR) and for RESHER (STATEDIR/resher) when it exists, counting the entries of `queue/` and of the split groups, then `events` and the last lines of `events.log`. When the state cannot be read it SHALL write `DIR/unread-trainq.txt` naming the failure. The health service SHALL run it as root beside the units collector while the queue is enabled.

#### Scenario: the collector writes the queue's state {#deployment/FR-1625/S1}
- **GIVEN** a state directory with one queued entry, one in a split group, a RESHER flight and pause file and one event line
- **WHEN** the collector runs with a `systemctl` stub that answers `active`
- **THEN** `trainq.txt` holds the unit line, `queued=2` with the older mtime, the RESHER line with its flight and `paused=1`, and the event line; for a missing state directory `unread-trainq.txt` names it
