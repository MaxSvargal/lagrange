## ADDED Requirements

### Requirement: `coding-loop/FR-446` - a warm seed per lock key

The loop host SHALL keep a seed per key under `_loop/warm/<key>/`, where
`key` is the hash of `mix.lock`, the Elixir version, the OTP release,
`MIX_ENV` and the dependency-naming `config/*.exs` files. A seed SHALL hold
`deps/` and the dependency apps of `_build/<env>/lib`, and a `COMPLETE`
file written last by rename with a manifest of file sizes. A seed without
`COMPLETE`, or whose files do not match the manifest, SHALL NOT be read and
SHALL be rebuilt. After a landing moves the base, the watch SHALL build the
seed of the new key when it is absent, one writer per key. The host SHALL
keep the newest 3 keys and drop a key unused for 7 days, never the key of a
live slot.

#### Scenario: a changed lock builds a new seed once {#coding-loop/FR-446/S1}
- **GIVEN** a base whose `mix.lock` changed and two watch ticks at once
- **WHEN** both find the new key absent
- **THEN** one builds it, the other finds `COMPLETE` and builds nothing, and the key differs from the old one

#### Scenario: a half-written or damaged seed is not read {#coding-loop/FR-446/S2}
- **GIVEN** a seed with no `COMPLETE`, and one whose file is shorter than its manifest says
- **WHEN** a slot is seeded
- **THEN** neither is read, both are rebuilt, and the slot holds the whole copy

#### Scenario: pruning spares a live key {#coding-loop/FR-446/S3}
- **GIVEN** 5 keys, one of them unused for 8 days and held by a live slot
- **WHEN** the host prunes
- **THEN** the 3 newest and the live key remain

### Requirement: `coding-loop/FR-447` - a loop takes a warm slot at a fixed path

`Lagrange.Loop.Worktree` SHALL give a loop and the prepush checkout a slot
from a pool of fixed paths `_loop/slots/<n>`, sized by the host's seat
budget, in place of adding a worktree and preparing it from nothing. Taking a
slot SHALL lock it, switch it to the loop's branch cut from the base, remove
every untracked and ignored file except `deps/` and `_build/`, and run
`mix deps.get` and an incremental `mix compile`. A slot that does not exist,
or whose lock key moved, SHALL be seeded from the seed of its key
(read-only dependency sources hard-linked, `_build/` copied, links repaired
as in `testing/FR-1175`). A slot SHALL NOT change path. A loop that finds no
free slot SHALL wait in the admission queue. Returning a slot SHALL detach
it at the base and release its lock. A take that leaves `git status` not
clean SHALL fail the take.

#### Scenario: a second loop reuses the slot {#coding-loop/FR-447/S1}
- **GIVEN** a slot used by an ended loop at the same lock key
- **WHEN** a new loop takes it
- **THEN** `mix compile` compiles no dependency and the slot's path is unchanged

#### Scenario: no state crosses loops {#coding-loop/FR-447/S2}
- **GIVEN** a returned slot holding an untracked file and a dirty tracked file left by its last loop
- **WHEN** the next loop takes it
- **THEN** `git status` is clean and `deps/` and `_build/` are intact

#### Scenario: a full pool waits {#coding-loop/FR-447/S3}
- **GIVEN** a pool of 1 slot held by a live loop
- **WHEN** a second loop asks for a slot
- **THEN** it is queued, no worktree is added, and it takes the slot once returned

### Requirement: `coding-loop/FR-448` - dependencies come from the cache before the network

When the seed of a slot's key exists, `mix deps.get` in the slot SHALL run
with `HEX_OFFLINE=1`. When it fails offline, it SHALL run once more with the
network and the preparation event SHALL record a miss. A git dependency
SHALL be taken from the seed, not fetched.

#### Scenario: a hit uses no network {#coding-loop/FR-448/S1}
- **GIVEN** a seed for the lock's key and a `mix` stub that fails on any network access
- **WHEN** a slot is prepared
- **THEN** the stub saw `HEX_OFFLINE=1` and the preparation passes

#### Scenario: a miss falls back once {#coding-loop/FR-448/S2}
- **GIVEN** a seed missing one package
- **WHEN** a slot is prepared
- **THEN** one offline and one online `deps.get` ran, and the event records a miss

### Requirement: `coding-loop/FR-449` - finished loops free their slot and worktree, parked runs keep theirs

`Gc` SHALL return the slot of a loop that has ended and SHALL remove a
worktree that no task run names. A loop with a `waiting` or `stalled` task
run SHALL keep its slot or worktree (`coding-loop/FR-374`). The watch SHALL
report a slot held longer than the loop's maximum age. `gc --dry-run` SHALL
list what it would return or remove.

#### Scenario: an ended loop frees its slot {#coding-loop/FR-449/S1}
- **GIVEN** a slot held by an ended loop with no waiting run
- **WHEN** `Gc` runs
- **THEN** the slot is free and detached at the base

#### Scenario: a parked run keeps its slot {#coding-loop/FR-449/S2}
- **GIVEN** an ended loop with a `waiting` run in a slot
- **WHEN** `Gc` runs
- **THEN** the slot is still held by that run

### Requirement: `coding-loop/FR-450` - a read-only command that finds the build locked builds privately

A gate command that `.gatehouse.exs` declares read-only and that finds its
checkout's build lock held SHALL run with a private `MIX_BUILD_PATH` copied
from the checkout's `_build/` and SHALL remove it afterwards. A command not
declared read-only SHALL keep the single build and its lock.

#### Scenario: two read-only commands do not wait {#coding-loop/FR-450/S1}
- **GIVEN** one command holding the build lock and a declared read-only command
- **WHEN** the second starts
- **THEN** it starts at once with its own build path and the path is gone when it ends

#### Scenario: a writing command still waits {#coding-loop/FR-450/S2}
- **GIVEN** the same held lock and a command not declared read-only
- **WHEN** it starts
- **THEN** it waits on the lock and uses `_build/`

### Requirement: `coding-loop/FR-451` - every preparation records its cost

Each slot take and each prepush preparation SHALL record a `prepared` event
with `wall_ms`, `cpu_ms`, `source` (`slot`, `seed` or `cold`) and whether the
seed was hit. The loop CLI SHALL print the median and 90th percentile of
`wall_ms` and the hit rate over a window.

#### Scenario: the event carries the cost {#coding-loop/FR-451/S1}
- **GIVEN** a take from a seed with a stubbed clock and CPU reading
- **WHEN** it ends
- **THEN** one `prepared` event holds the wall and CPU times, `source: seed` and the hit

#### Scenario: the CLI prints the rate {#coding-loop/FR-451/S2}
- **GIVEN** 10 events, 9 hits
- **WHEN** the report is asked for
- **THEN** it prints a hit rate of 90 percent and the medians
