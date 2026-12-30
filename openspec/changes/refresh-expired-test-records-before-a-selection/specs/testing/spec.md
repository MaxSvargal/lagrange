## ADDED Requirements

### Requirement: `testing/FR-12278` - a selection records the test files it would widen for

A test file with no valid compiler record (`testing/FR-12202`) keeps its
module links (`testing/FR-12205`), so a change to one function selects it by
all its modules reach. When a selection by function holds such test files,
chosen neither by their own change nor by a global file, the run SHALL
predict how many of them a record would leave out: for each app, their number
times the share of the app's recorded test files that the selection leaves
out, or all of them when the app has no recorded test file. From 50 files on
the run SHALL load the ones of each app with any to leave out, with the
compiler's links traced and with no test run, SHALL record each file that
loads, and SHALL select once more. A test file that does not load SHALL be
named with its reason, SHALL keep its module links and SHALL NOT cost another
file its record. Below 50, and for files named by hand, the run SHALL load
nothing.

A gate that drops the passes whose key moved while it ran SHALL NOT count a
compiler record written during the gate as such a move.

#### Scenario: a macro every test file uses changed earlier {#testing/FR-12278/S1}
- **GIVEN** 50 test files whose records expired with a macro they use, where the first calls `A.one` and the others call `A.two`
- **WHEN** `A.one` changes and a selection runs
- **THEN** the 50 files are loaded once, no test runs, each has a valid record, and the selection holds the first file alone

#### Scenario: a test file that does not load {#testing/FR-12278/S2}
- **GIVEN** the files of S1, where the changed macro file makes the second raise while it loads
- **WHEN** `A.one` changes and a selection runs, and then another
- **THEN** the first selection names the second file with its reason and holds the first and the second, the other 49 have a valid record, and the second selection loads nothing and holds the same two

#### Scenario: fewer files than a load pays for {#testing/FR-12278/S3}
- **GIVEN** 49 test files whose records expired
- **WHEN** a change selects all of them
- **THEN** all 49 are selected and none is loaded

#### Scenario: a change that selects every recorded file {#testing/FR-12278/S4}
- **GIVEN** 50 test files whose records expired and one with a valid record
- **WHEN** a change selects the recorded file too
- **THEN** all 51 are selected and none is loaded

#### Scenario: a pass whose run gave the file its record {#testing/FR-12278/S5}
- **GIVEN** a gate that started with a test file that has no valid record
- **WHEN** the test file passes in the gate, and its run writes the record
- **THEN** the gate keeps the pass

### Requirement: `testing/FR-12279` - one walk of the graph serves every test file

The closures and the keys of all test files SHALL come from one walk of the
graph's strongly connected components, in which each component gathers the
marks of the components it reaches once. A closure and a key SHALL equal those
of a walk that starts at that test file alone.

#### Scenario: any graph, cycles included {#testing/FR-12279/S1}
- **GIVEN** any graph of up to 12 nodes, any marks on its nodes and any set of starts
- **WHEN** the walk runs once for all the starts
- **THEN** each start has exactly the marks of the nodes a walk from it alone visits
