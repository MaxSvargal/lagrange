## ADDED Requirements

### Requirement: `coding-loop/FR-1919` - no mix command builds or tests on a loop host that has a check host

On a loop host with a check host, every mix command that compiles or
tests, from any process of the host (a coder's or a reviewer's turn, a git
hook, a slot's preparation, a plugin hook, a train, a lane), SHALL run on a
lane-gate seat of the check host, in the seat's warm build, with its output
and exit status brought back to the caller. While every seat is busy the
command SHALL wait for one. It SHALL run on the loop host only when the
check host does not answer, and then say `build:fallback:130` once. The
loop's own VM, `mix lagrange.loop`, SHALL run on the loop host on a build
the seat compiled for its tree and sent back, not on a build of its own.

#### Scenario: a turn's mix command runs on the check host {#coding-loop/FR-1919/S1}
- **GIVEN** a work tree on the loop host with a staged file, an untracked file and a local `_build`
- **WHEN** a mix command that rewrites a file runs there
- **THEN** it runs in a seat of the check host, its output and exit come back, the rewritten file is changed here, the index and the untracked file stay as they were, and the seat never saw the local `_build`

### Requirement: `coding-loop/FR-1920` - the health pass raises a build on the loop host and a fallback

The health pass SHALL raise `build:130` when a beam of the loop host has
run for 2 minutes or more in a directory holding `mix.exs`, other than the
loop's own VM that `lagrange-mix` started, naming each such directory, its
account, pid and age. It SHALL raise `build:fallback:130` when such a beam
runs as a fallback, or an account's fallback log holds a line of the last
hour.

#### Scenario: the collector names the beams that build or test {#coding-loop/FR-1920/S1}
- **GIVEN** beams of 300 s in a mix project with no marker or a marker of another pid, one of 900 s marked as its own loop VM, one fallback of 200 s, and one beam of 60 s
- **WHEN** the collector runs
- **THEN** `builds-host.txt` names the first as `build` and the fallback as `fallback`, and neither the loop VM nor the 60 s beam

#### Scenario: the pass raises build:130 and build:fallback:130 {#coding-loop/FR-1920/S2}
- **GIVEN** a `builds-host.txt` with one `build` and one `fallback` line
- **WHEN** the health pass runs
- **THEN** it finds `build:130`, naming the directory, account, pid and age, and `build:fallback:130`, and nothing once the file is empty
