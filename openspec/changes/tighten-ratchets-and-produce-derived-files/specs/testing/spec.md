Freeze reason: these requirements remove a failure class from the commit
path and a hand-edit step from every lane; they add no gate step.

## ADDED Requirements

### Requirement: `testing/FR-1037` - a commit carries its regenerated files

Before a commit is made in a gated checkout, each regenerating step
whose inputs the staged diff touches SHALL run its writer within a
stated time cap, cheapest first, and the writer's output SHALL be
staged into that commit. A writer that fails SHALL refuse the commit,
naming the step and its error. A writer that does not fit the cap SHALL
run in the background gate run before its steps; its output SHALL be
left in the working tree and listed in the verdict, and SHALL NOT make
the verdict red.

#### Scenario: a new public function {#testing/FR-1037/S1}
- **GIVEN** a staged diff that adds a public function to a public kernel module and does not touch `packages/lagrange_kernel/api.snapshot`
- **WHEN** the agent runs `git commit` and the background gate run ends
- **THEN** the commit holds the function, the working tree holds the snapshot row for it, the verdict is `ok` and lists `packages/lagrange_kernel/api.snapshot` as derived, and no other package's snapshot changed

#### Scenario: an unformatted file {#testing/FR-1037/S2}
- **GIVEN** a staged Elixir file that `mix format --check-formatted` refuses
- **WHEN** the agent runs `git commit`
- **THEN** the committed file is formatted, and the working tree holds no unstaged change to it

#### Scenario: the hook stays within its cap {#testing/FR-1037/S3}
- **GIVEN** the staged diff of S1 and a cap of 3 s
- **WHEN** the agent runs `git commit`
- **THEN** the commit returns within the cap plus the guards' time, and no compile ran inside the hook

### Requirement: `testing/FR-1038` - a green run lowers its rows

When every step of a gate run passes, each limit row above its measure
SHALL be lowered to the measure plus its kind's headroom, never above
the old row, and each debt row that matches nothing SHALL be removed.
The lowered and removed rows SHALL be committed in a commit of their
own that holds no other change and names each row. Nothing SHALL be
written when the working tree holds another change, or while a coding
loop drives the session.

#### Scenario: a measure that fell {#testing/FR-1038/S1}
- **GIVEN** `ops/baselines/cited_ids.tsv` with `agents 704` while the measure is 703 and the kind's headroom is 0
- **WHEN** a gate run passes
- **THEN** a new commit holds only the row, now `agents 703`, and its message and the run's summary name the row

#### Scenario: a stale debt row {#testing/FR-1038/S2}
- **GIVEN** a debt row in `ops/baselines/boundary_opt_outs.tsv` for a package with no opt-out left
- **WHEN** a gate run passes
- **THEN** the row is removed in a commit holding only ratchet files, and the run's summary names it

#### Scenario: a red run {#testing/FR-1038/S3}
- **GIVEN** the rows of S1 and a run where `format` fails
- **WHEN** the run ends
- **THEN** no ratchet file is changed

#### Scenario: the loop drives {#testing/FR-1038/S4}
- **GIVEN** the rows of S1 and a session with `GATEHOUSE_LOOP` set
- **WHEN** a gate run passes
- **THEN** no ratchet file is changed and no commit is made

### Requirement: `testing/FR-1039` - derived tables are produced, not committed

The gate table and the codemap tables SHALL be produced from their
sources into the build directory on demand and SHALL NOT be committed.
`mix gatehouse.brief` SHALL print them. A committed doc SHALL hold no
generated table markers.

#### Scenario: two lanes add steps {#testing/FR-1039/S1}
- **GIVEN** two branches from one base that each add a gate step
- **WHEN** they are merged
- **THEN** the merge has no conflict in `docs/agents/`, and `mix gatehouse.brief --gates` prints both steps

#### Scenario: a marker committed {#testing/FR-1039/S2}
- **GIVEN** a staged `docs/agents/gates.md` holding a `gates:start` marker
- **WHEN** `mix docs.rules` runs
- **THEN** it fails, naming the file and the marker

## MODIFIED Requirements

### Requirement: `testing/FR-301` — the codemap table is generated

The codemap's package and context table SHALL be generated from the
project's packages, domains, layers and moduledocs into the build
directory on demand, and `mix gatehouse.brief --codemap` SHALL print
it. The table SHALL NOT be committed, so no gate compares a committed
copy with a fresh generation.

#### Scenario: a new context appears in the map {#testing/FR-301/S1}
- **WHEN** a context is added and `mix gatehouse.brief --codemap` runs
- **THEN** the table has its row with path, layer and first moduledoc sentence

#### Scenario: a stale table is reported {#testing/FR-301/S2}
- **WHEN** a context is renamed while a committed doc still holds a copy of the table between `codemap:start` markers
- **THEN** `mix docs.rules` reports the committed copy (`testing/FR-1039/S2`), and `mix gatehouse.brief --codemap` shows the new name
