## ADDED Requirements

### Requirement: `coding-loop/FR-2170` - the loop's VM and read-only commands take no fallback slot

On a loop host, `lagrange-mix` SHALL never take a fallback slot for
`mix lagrange.loop ...`: when the seat compile of its build is refused for
busy seats or the check host does not answer, the VM SHALL run, as
`local-vm`, on the cached build of the same tree, else on the newest cached
build of the repository, and SHALL wait for a seat only when the repository
has no cached build. `mix help` and `mix lagrange.loop` with the subcommand
`status`, `inbox`, `metrics`, `results`, `roadmap` or `log` SHALL run at
once, in or outside a git work tree, on the newest cached build of the
repository when one exists, else with the real mix here at nice 19, and
SHALL neither take a slot nor ask a seat.

#### Scenario: a watch VM with busy seats holds no slot {#coding-loop/FR-2170/S1}
- **GIVEN** a loop host with one fallback slot, a check host that refuses for busy seats and an older cached build of the repository
- **WHEN** `mix lagrange.loop watch` starts, then another command needs a fallback while the watch runs
- **THEN** the watch runs as `local-vm` on the older build and the slot file is not locked by it, and the other command takes the slot

#### Scenario: a read-only command outside a work tree starts with every slot taken {#coding-loop/FR-2170/S2}
- **GIVEN** every fallback slot held by another process and a directory outside any git work tree
- **WHEN** `mix lagrange.loop metrics` and `mix help` run there
- **THEN** each runs at once, says nothing about slots, and no bundle is sent

### Requirement: `coding-loop/FR-2171` - a fallback slot is a lease with a maximum age

A process holding a fallback slot SHALL write its pid, its start time in
UTC and its command line into the slot file. A slot whose holder started
more than `LAGRANGE_MIX_SLOT_MAX_S` (7200) seconds ago SHALL no longer
count toward `LAGRANGE_MIX_LOCAL_SLOTS`: a run that finds no free slot
SHALL take the oldest expired one over through a new generation of its
file, say once on stderr `reclaimed slot N from PID (COMMAND) after HOURS
h`, and append that line to `build-fallback.log`. It SHALL never signal the
holder. A slot whose holder has exited is free, as before.

#### Scenario: an expired slot is reclaimed and its holder lives {#coding-loop/FR-2171/S1}
- **GIVEN** one fallback slot held by a live process whose slot record started three hours ago, `LAGRANGE_MIX_SLOT_MAX_S=7200`, and room on the loop host
- **WHEN** a mix command falls back
- **THEN** it runs here, says `reclaimed slot 1` naming the pid and command once, logs the line, and the holder is still running

#### Scenario: a slot within its lease is not reclaimed {#coding-loop/FR-2171/S2}
- **GIVEN** one fallback slot held by a live process whose record started ten minutes ago
- **WHEN** a mix command falls back
- **THEN** it says every slot is taken and waits, and runs once the holder exits
