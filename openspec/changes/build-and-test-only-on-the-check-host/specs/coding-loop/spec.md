## ADDED Requirements

### Requirement: `coding-loop/FR-1919` - no mix command builds or tests on a loop host that has a check host

On a loop host with a check host, every mix command that compiles or
tests, from any process of the host (a coder's or a reviewer's turn, a git
hook, a slot's preparation, a plugin hook, a train, a lane), SHALL run on a
lane-gate seat of the check host, in the seat's warm build, with its output
and exit status brought back to the caller. Only when every seat of the
check host is busy, a check host that does not answer counting as busy,
MAY the command run on the loop host, at the lowest priority and only while
the loop host's one-minute load average is below its core count; it SHALL
then say `build:fallback:130` once. Otherwise the command SHALL wait and
take the first free seat of either host. The loop's own VM, `mix
lagrange.loop`, SHALL run on the loop host on a build the seat compiled for
its tree and sent back, not on a build of its own. There is no estimator
and no setting for this rule.

#### Scenario: a turn's mix command runs on the check host {#coding-loop/FR-1919/S1}
- **GIVEN** a work tree on the loop host with a staged file, an untracked file and a local `_build`
- **WHEN** a mix command that rewrites a file runs there
- **THEN** it runs in a seat of the check host, its output and exit come back, the rewritten file is changed here, the index and the untracked file stay as they were, and the seat never saw the local `_build`

#### Scenario: every seat busy and room on the loop host {#coding-loop/FR-1919/S2}
- **GIVEN** a check host that refuses for busy seats and a loop host whose load is under its cores
- **WHEN** a mix command runs
- **THEN** it runs on the loop host as a fallback, says `build:fallback:130` once naming the busy seats, and never on the seat

#### Scenario: every seat busy and no room on the loop host {#coding-loop/FR-1919/S3}
- **GIVEN** a check host that refuses once for busy seats and a loop host whose load is at its cores
- **WHEN** a mix command runs
- **THEN** it says once that it waits for the first free seat, runs on the seat when one frees, and never on the loop host

### Requirement: `coding-loop/FR-1920` - the health pass raises a build on the loop host and a fallback

The health pass SHALL raise `build:130` when a beam of the loop host has
run for 2 minutes or more in a directory holding `mix.exs`, other than the
loop's own VM that `lagrange-mix` started, while a seat of the check host is
free (`lagrange-lane-gate REPO seats`), naming each such directory, its
account, pid and age, and the free seats. It SHALL raise `build:fallback:130` when such a beam
runs as a fallback, or an account's fallback log holds a line of the last
hour.

#### Scenario: the collector names the beams that build or test {#coding-loop/FR-1920/S1}
- **GIVEN** beams of 300 s in a mix project with no marker or a marker of another pid, one of 900 s marked as its own loop VM, one fallback of 200 s, and one beam of 60 s
- **WHEN** the collector runs
- **THEN** `builds-host.txt` names the first as `build` and the fallback as `fallback`, and neither the loop VM nor the 60 s beam, and `seats-host.txt` names the free seats of one repository and the other as unreachable

#### Scenario: the pass raises build:130 and build:fallback:130 {#coding-loop/FR-1920/S2}
- **GIVEN** a `builds-host.txt` with one `build` and one `fallback` line and a `seats-host.txt` with a free seat
- **WHEN** the health pass runs
- **THEN** it finds `build:130`, naming the directory, account, pid and age, and `build:fallback:130`, and nothing once the file is empty

#### Scenario: no build:130 while every seat is busy {#coding-loop/FR-1920/S3}
- **GIVEN** a `builds-host.txt` with a `build` and a `fallback` line and a `seats-host.txt` with one repository busy and one unreachable
- **WHEN** the health pass runs
- **THEN** it finds `build:fallback:130` and no `build:130`
