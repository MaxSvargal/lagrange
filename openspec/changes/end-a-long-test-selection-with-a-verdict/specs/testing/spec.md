## MODIFIED Requirements

### Requirement: `testing/FR-1437` - Gatehouse reads the host's seats file
`Gatehouse.HeavyRun.Remote.seats/1` SHALL add the seats the host seats file
(`GATEHOUSE_HEAVY_SEATS`, default `/etc/lagrange/heavy-seats.exs`) names for
the checkout's repository, by the basename of its main checkout (for a
linked worktree, the directory that holds its common `.git`), to the seats of
`.gatehouse.exs`; a seat named in both is taken from `.gatehouse.exs`. A
missing or unreadable file adds none. `GATEHOUSE_LOCAL_ONLY=1` still gives
none, but `seats/2` with `parts: true` SHALL give them when
`GATEHOUSE_PARTS=1` is set too, and there a clone `NAME-N` SHALL take the
seats of `NAME`.

#### Scenario: a host file adds a check host {#testing/FR-1437/S1}
- **GIVEN** a checkout `lagrange` with the handback seat `dev1`, and a seats file naming `check` for `lagrange` and `other` for `resher`
- **WHEN** its seats are read
- **THEN** they are `dev1` and `check`

#### Scenario: a linked worktree takes its main checkout's seats {#testing/FR-1437/S2}
- **GIVEN** the seats file of S1 and a worktree `slot-3` whose `.git` file points into `lagrange/.git/worktrees/slot-3`
- **WHEN** its seats are read
- **THEN** they hold `check`

#### Scenario: a run kept on its host gives its parts other seats where the host allows it {#testing/FR-1437/S3}
- **GIVEN** `GATEHOUSE_LOCAL_ONLY=1` and a seats file naming one other host
- **WHEN** the seats are read for a part, with and without `GATEHOUSE_PARTS=1`, and for a whole gate with it
- **THEN** only the part with `GATEHOUSE_PARTS=1` gets the seat

### Requirement: `testing/FR-2045` - a file's pass is recorded once the file is done, not when the suite ends

While a run goes on, the recorder SHALL record a test file's pass once
every module the file defines is loaded, every test module of it has
finished, at least one of its tests passed and none failed, at the latest a
few seconds after its last module finished, and with it the file's recorded
times; a file every test of which was skipped or excluded it SHALL then
record as a skip. The modules a file defines are those of its syntax tree,
none of a string or a `quote`. A run that is stopped, killed or
ends red afterwards SHALL keep the passes it recorded. A file whose key had
no pass before the run, recorded by it and failing afterwards, SHALL lose
the pass and SHALL NOT be reported as a closure miss; a file whose key had
a pass before the run and fails SHALL still be a closure miss
(`testing/FR-004`). A file a module of which has not been loaded yet SHALL
NOT be recorded before the suite ends.

#### Scenario: a passed file is kept when the run stops {#testing/FR-2045/S1}
- **GIVEN** a run whose file's only module passed and finished
- **WHEN** a second passes and the run is then stopped
- **THEN** the file's key has a recorded pass

#### Scenario: a later failure undoes the run's own pass only {#testing/FR-2045/S2}
- **GIVEN** a file recorded during the run, and another whose key passed before the run
- **WHEN** a test of each fails afterwards and the suite ends
- **THEN** the first loses its pass and is no closure miss; the second is a closure miss

#### Scenario: a file still compiling waits {#testing/FR-2045/S3}
- **GIVEN** a file defining two modules, the first finished and the second not loaded
- **WHEN** two seconds pass
- **THEN** no pass is recorded for the file

#### Scenario: a stopped run keeps times and skips {#testing/FR-2045/S4}
- **GIVEN** a run whose first file passed and whose second was skipped whole
- **WHEN** a second passes and the run is then stopped
- **THEN** the first file's time and its tests' times are recorded, and the second file is recorded as a skip

#### Scenario: a module in a string holds no pass back {#testing/FR-2045/S5}
- **GIVEN** a file whose only module holds `defmodule` in a string and in a `quote`
- **WHEN** the module passed and a second passes
- **THEN** the file's key has a recorded pass before the suite ends

### Requirement: `testing/FR-2079` - a read-only shared pass store joins the selection

Before `Gatehouse.Tests.Affected.select/3` selects, it SHALL copy into the
local store each pass the shared store `GATEHOUSE_SHARED_PASSES` (a
directory or `HOST:PATH`) holds and the local store lacks, by closure key,
and SHALL NOT write the shared store. A copied pass SHALL keep the time the
shared store recorded it. When the shared store cannot be
listed, the selection SHALL use the local store and print one line saying
so.

#### Scenario: a file passed in the shared store under its key is not selected {#testing/FR-2079/S1}
- **GIVEN** a shared store holding a pass under test A's current key
- **WHEN** a selection runs
- **THEN** A is not selected and the shared store is unchanged

#### Scenario: a shared pass under another key selects the file {#testing/FR-2079/S2}
- **GIVEN** a shared store holding a pass under test A's key, and a change in A's closure since
- **WHEN** a selection runs
- **THEN** A is selected

#### Scenario: an unreachable shared store degrades to the local one {#testing/FR-2079/S3}
- **GIVEN** a shared store path that does not exist
- **WHEN** a selection runs
- **THEN** it prints one `shared passes unreachable` line and selects on the local store

#### Scenario: a merged pass ages from its first record {#testing/FR-2079/S4}
- **GIVEN** a shared store holding a pass recorded 40 days ago
- **WHEN** it is merged and the local store is pruned at 30 days
- **THEN** the local store no longer holds the pass

## ADDED Requirements

### Requirement: `testing/FR-12281` - a selection longer than the time left is said and cut before it starts

When `GATEHOUSE_RERUNS_UNTIL` is set and the planned wall time of a
selection (`testing/FR-1243`) at the host's load is longer than the time left
until then, `mix gatehouse.affected` SHALL print both times before its first
lane starts, and SHALL cut the selected files by their predicted times into
parts that each fit: one runs here, and one, as the step `test.affected` with
`--files`, on each seat of another host that has room. No file SHALL be
dropped: a file that fits no part SHALL run here and the line SHALL name the
longest one. With no such seat all files SHALL run here and the line SHALL say
why. A red part SHALL fail the step with its output; a part its seat did not
start SHALL run here; a red local part SHALL stop the others. A run with
`--files` SHALL NOT be cut.

#### Scenario: a long selection is said and cut {#testing/FR-12281/S1}
- **GIVEN** files of 400, 300, 300 and 200 recorded seconds, one lane, 650 s left and one other seat with room
- **WHEN** the step plans its queue
- **THEN** it prints the two times and that it is cut into 2 parts, each of at most 650 s, which together hold every file

#### Scenario: no seat takes a part {#testing/FR-12281/S2}
- **GIVEN** files longer than the time left and one other seat, which has no room or does not answer
- **WHEN** the step plans its queue
- **THEN** the line names the seat and why, and every file runs here

#### Scenario: a file longer than the wall {#testing/FR-12281/S3}
- **GIVEN** one file whose recorded time alone is longer than the time left
- **WHEN** the step plans its queue
- **THEN** the line names the file, which runs here

#### Scenario: a part ends red or is not started {#testing/FR-12281/S4}
- **GIVEN** a cut selection with one part on another seat
- **WHEN** the part ends red, or its seat does not start it
- **THEN** the step fails with the part's output, or runs the part's files here
