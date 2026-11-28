## ADDED Requirements

### Requirement: `coding-loop/FR-1872` - a coder task gets its context pack

The runner SHALL put in each coder task's prompt a context pack composed
from files only: the task's last red (its first line, at most 400 bytes)
when it has one; each path the task names or its change's `contract.yaml`
names for the task's scenarios, with the path's line count; the line span
of each module the task text names in that path, and the line of each
function it names as `name/arity`; for a test path, the line of each
scenario id the task names; and, when no skill carries the task, the
task's text and the scenario lines it names. A path absent from the tree
SHALL be listed as a new file. The pack SHALL name nothing the task and
its contract do not name.

#### Scenario: the pack names the task's files and spans {#coding-loop/FR-1872/S1}
- **GIVEN** a fixture task naming `lib/a.ex` with module `Fix.A` and function `run/2`, and a contract test holding scenario `fix/FR-1/S1`
- **WHEN** the pack of the task is built
- **THEN** it holds `lib/a.ex` with its line count, the span of `Fix.A`, the line of `run/2` and the test path with the line of `fix/FR-1/S1`, and no path the task does not name

#### Scenario: a missing path is a new file {#coding-loop/FR-1872/S2}
- **GIVEN** a task naming `lib/new.ex`, which the tree lacks
- **WHEN** the pack is built
- **THEN** the line of `lib/new.ex` says it is not in the tree and a new file

#### Scenario: text and red only when due {#coding-loop/FR-1872/S3}
- **GIVEN** a task with a last red of two lines
- **WHEN** the pack is built with `text: false`, then with `text: true`
- **THEN** both hold the red's first line only, the first holds no task text, and the second holds the task text and the scenario lines it names

#### Scenario: the first prompt carries the pack {#coding-loop/FR-1872/S4}
- **GIVEN** a prompt context with a pack
- **WHEN** `Prompt.first/1` and `Prompt.next/1` render it
- **THEN** each holds the pack once, after the task body, and a context without a pack renders as before

### Requirement: `coding-loop/FR-1873` - the pack is bounded by `pack_bytes`

The pack SHALL be at most `loop: [pack_bytes:]` bytes (default 6000), cut
at a line boundary, ending in a line that gives the cap and the count of
lines left out. `pack_bytes: 0` SHALL give no pack and a prompt equal to
the one without this requirement.

#### Scenario: a cut is counted {#coding-loop/FR-1873/S1}
- **GIVEN** a task naming ten paths and a cap that fits four of their lines
- **WHEN** the pack is built
- **THEN** it is within the cap, holds four path lines whole and ends with the cut line naming the cap and the lines left out

#### Scenario: zero turns it off {#coding-loop/FR-1873/S2}
- **GIVEN** `pack_bytes: 0`
- **WHEN** the pack is built
- **THEN** it is the empty string

#### Scenario: the default is 6000 {#coding-loop/FR-1873/S3}
- **GIVEN** the loop's default config
- **WHEN** `pack_bytes` is read
- **THEN** it is 6000

#### Scenario: the measure on the fixture {#coding-loop/FR-1873/S4}
- **GIVEN** a fixture task naming three files, one test and two scenarios
- **WHEN** the pack is built
- **THEN** each named path, module span and function line is in it, and its bytes are under 10 percent of the fixture change's `tasks.md` plus spec bytes
