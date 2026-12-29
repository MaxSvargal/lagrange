## MODIFIED Requirements

### Requirement: `coding-loop/FR-1919` - no mix command builds or tests on a loop host that has a check host

On a loop host with a check host, every mix command that compiles or
tests, from any process of the host (a coder's or a reviewer's turn, a git
hook, a slot's preparation, a plugin hook, a train, a lane), SHALL run on a
lane-gate seat of the check host, in the seat's warm build, with its output
and exit status brought back to the caller. The check hosts are a list, the
first the primary. Only when every seat of the primary is busy, a primary
that does not answer counting as busy, MAY the command run elsewhere: on a
seat of a further check host of the list, sent as a fallback claim that
host's lane gate refuses while its CPU is at or over its ceiling
(`deployment/FR-1677`); else on the loop host, while the loop host has room.
A host has room while its CPU busy share, the user, nice, system, irq,
softirq and steal ticks over all ticks between two readings of `/proc/stat`
`LAGRANGE_MIX_CPU_SAMPLE_S` (1) seconds apart, is under
`LAGRANGE_MIX_CPU_CEIL_PCT` (80), its available memory (`MemAvailable`) is
at least `LAGRANGE_MIX_MEM_FLOOR_KB` (8 GB), and its temp directory and the
work tree each have `LAGRANGE_MIX_DISK_FLOOR_KB` (8 GB) free; the load average is no
test. A run on the loop host SHALL hold one of the host's
`LAGRANGE_MIX_LOCAL_SLOTS` fallback slots (the cores divided by 4, at least
1), taken only once the room test passes, and SHALL run at the lowest
priority, nice 19 and, where a systemd user scope starts, `CPUWeight=idle`.
The same room and slot admit a light gate's run in the warm checkout
(`deployment/FR-2022`). A run on the loop host SHALL use the deps of its
tree's `mix.lock`, fetched into the shim's cache keyed by that lock,
never a shared deps directory the caller names. Before its disk test the
shim SHALL remove its own `stale-*` and `*.part` directories under its
cache that are older than an hour. Each fallback run SHALL say `build:fallback:HOST
REASON` once, HOST the host it ran on, and append its row to the account's
`build-fallback.log`, one row for each. REASON, and the line that says a run
waits, SHALL carry each check host that refused the run and the refusal its
lane gate gave. Otherwise the command SHALL wait, say once why, test
every host and the room again every poll, and take the first free seat or
room. `mix gatehouse.seat.prune` on a host that runs it itself SHALL wait
for neither the room nor a slot, since it frees the disk the floor
measures. The loop's own VM, `mix lagrange.loop`, SHALL run on the loop host on
a build the seat compiled for its tree and sent back, not on a build of its
own. There is no estimator for this rule; the ceiling, the slots and the
floor are role settings.

#### Scenario: a turn's mix command runs on the check host {#coding-loop/FR-1919/S1}
- **GIVEN** a work tree on the loop host with a staged file, an untracked file and a local `_build`
- **WHEN** a mix command that rewrites a file runs there
- **THEN** it runs in a seat of the check host, its output and exit come back, the rewritten file is changed here, the index and the untracked file stay as they were, and the seat never saw the local `_build`

#### Scenario: every seat busy and the loop host's CPU under the ceiling {#coding-loop/FR-1919/S2}
- **GIVEN** a check host that refuses for busy seats and a loop host whose CPU is 79% busy
- **WHEN** a mix command runs
- **THEN** it runs on the loop host as a fallback in an idle scope, says `build:fallback:130` once naming the busy seats, and never on the seat

#### Scenario: every seat busy and the loop host's CPU at the ceiling {#coding-loop/FR-1919/S3}
- **GIVEN** a check host that refuses once for busy seats and a loop host whose CPU is 80% busy
- **WHEN** a mix command runs
- **THEN** it says once that the CPU is at its ceiling and that it waits for the first free seat, runs on the seat when one frees, and never on the loop host

#### Scenario: the slots cap the fallback runs {#coding-loop/FR-1919/S4}
- **GIVEN** a check host that does not answer, a loop host whose CPU is 79% busy and its one fallback slot held by another run
- **WHEN** a mix command runs
- **THEN** it says once that every slot is taken, waits, and runs on the loop host once the slot frees

#### Scenario: a disk under the floor holds the fallback {#coding-loop/FR-1919/S5}
- **GIVEN** a check host that does not answer, a loop host whose CPU is 79% busy and a disk floor over the free space
- **WHEN** a mix command runs
- **THEN** it says the free space is under the floor, waits, and never runs on the loop host

#### Scenario: a further check host takes the fallback under its ceiling {#coding-loop/FR-1919/S6}
- **GIVEN** a primary whose seats are busy, a second check host and a loop host whose CPU is 80% busy
- **WHEN** a mix command runs while the second host's CPU is 80% busy, then while it is 79% busy
- **THEN** the second host refuses the first with its ceiling and nothing runs; the second runs on its seat, says `build:fallback:HOST` once naming that host and the busy primary, and logs its row

#### Scenario: a fallback uses the deps of its own mix.lock {#coding-loop/FR-1919/S7}
- **GIVEN** a check host that does not answer, a loop host whose CPU is 79% busy and a caller whose `MIX_DEPS_PATH` names a shared deps directory
- **WHEN** a mix command runs on the loop host as a fallback
- **THEN** its `deps.get` and the command both use the cache directory keyed by the tree's `mix.lock`, never the shared one

#### Scenario: stale cache directories go before the disk test {#coding-loop/FR-1919/S8}
- **GIVEN** a `*.part` and a `stale-*` directory under the shim's cache two hours old and a `*.part` directory just written
- **WHEN** a mix command falls back to the loop host
- **THEN** the two old directories are gone and the new one stays

#### Scenario: the seat's cleanup never waits for the room it frees {#coding-loop/FR-1919/S9}
- **GIVEN** no check host that answers, a disk floor over the free space and no fallback slot
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** it runs on this host at once, at the lowest priority, and says nothing of the floor

#### Scenario: memory under the floor holds the fallback {#coding-loop/FR-1919/S10}
- **GIVEN** a check host that does not answer, a loop host whose CPU is 79% busy and 8191 MB of memory available
- **WHEN** a mix command runs, then again with 8192 MB available
- **THEN** the first says the memory is under the floor of 8192 MB, waits and never runs on the loop host; the second runs there as a fallback

#### Scenario: each check host's own refusal is said and logged {#coding-loop/FR-1919/S11}
- **GIVEN** two check hosts, the first refusing for its busy seats and the second for its CPU ceiling
- **WHEN** a mix command runs with the loop host at its CPU ceiling, then again with the loop host under it
- **THEN** the line that says the first run waits, and the `build:fallback:130` line and the log row of the second, name both hosts, each with the refusal of its lane gate

#### Scenario: a reason of several lines is one row {#coding-loop/FR-1919/S12}
- **GIVEN** a work tree whose bundle git refuses with a message of three lines
- **WHEN** a mix command falls back to the loop host
- **THEN** the log gains one row, with the first line of the message

### Requirement: `coding-loop/FR-1920` - the health pass raises a build on the loop host and a fallback

The health pass SHALL raise `build:130` when a beam of the loop host has
run for 2 minutes or more in a directory holding `mix.exs`, other than the
loop's own VM that `lagrange-mix` started, while a seat of the first check
host is free (`lagrange-lane-gate REPO seats`), naming each such directory,
its account, pid and age, and the free seats. It SHALL raise
`build:fallback:130` only when such a beam runs as a fallback while a seat
of the first check host is free, a routing fault. A fallback while every
seat is busy is allowed (`coding-loop/FR-1919`) and raises nothing; each
account's fallback log stays its record.

#### Scenario: the collector names the beams that build or test {#coding-loop/FR-1920/S1}
- **GIVEN** beams of 300 s in a mix project with no marker or a marker of another pid, one of 900 s marked as its own loop VM, one fallback of 200 s, and one beam of 60 s
- **WHEN** the collector runs
- **THEN** `builds-host.txt` names the first as `build` and the fallback as `fallback`, and neither the loop VM nor the 60 s beam, and `seats-host.txt` names the free seats of one repository and the other as unreachable

#### Scenario: the pass raises build:130 and build:fallback:130 while a seat is free {#coding-loop/FR-1920/S2}
- **GIVEN** a `builds-host.txt` with one `build` and one `fallback` line and a `seats-host.txt` with a free seat
- **WHEN** the health pass runs
- **THEN** it finds `build:130`, naming the directory, account, pid and age, and `build:fallback:130` naming the free seats, and nothing once the file is empty

#### Scenario: nothing while every seat is busy {#coding-loop/FR-1920/S3}
- **GIVEN** a `builds-host.txt` with a `build` and a `fallback` line, a fallback log row and a `seats-host.txt` with one repository busy and one unreachable
- **WHEN** the health pass runs
- **THEN** it finds neither `build:130` nor `build:fallback:130`
