## ADDED Requirements

### Requirement: `testing/FR-12202` - links between code come from the compiler

The links from a function or a module's body to another function, body or
module SHALL be read from what the compiler records for each source file: the
expanded definitions of each module it defines, the compiler events raised
while it compiles, and the module names in the evaluated configuration of
every loaded application. A link SHALL NOT be derived from source text where
the compiler records it. The record of a file SHALL be stored under a key over
the file, the files and the locked dependencies it depends on at compile time,
the record's format and the Elixir and OTP versions, and SHALL be read again
while that key holds. The record SHALL hold no configuration value other than
a module name.

#### Scenario: a call the source does not show {#testing/FR-12202/S1}
- **GIVEN** a fixture module whose function calls `B.run/0` through a macro of `A`, and another that calls it through an `import`
- **WHEN** the links are built
- **THEN** both functions link to `B.run`, and the first also links to the macro of `A`

#### Scenario: a module named only in configuration {#testing/FR-12202/S2}
- **GIVEN** a loaded application whose evaluated configuration names module `C` beside a password string
- **WHEN** the record is written
- **THEN** the tests of that application link to `C`, and the stored record does not hold the string

#### Scenario: an unchanged file {#testing/FR-12202/S3}
- **GIVEN** a stored record for files `a.ex` and `b.ex`, where neither depends on the other at compile time
- **WHEN** `a.ex` changes and the project compiles again
- **THEN** a new record is written for `a.ex` only

#### Scenario: a changed macro {#testing/FR-12202/S4}
- **GIVEN** a stored record for `user.ex`, which uses a macro of `macro.ex`
- **WHEN** the macro changes so that it calls `D.run/0`
- **THEN** the record of `user.ex` is written again and its function links to `D.run`

### Requirement: `testing/FR-12203` - each link says where it came from

Each link SHALL carry its source: `compiler`, `config`, `declared`, `source`
(a link only the text gives, such as a file named in a string), `module` (a
file with no compiler record) or `recorded` (a test run). `--explain` SHALL
print, for a test selected by a node, the chain of links from the test file to
that node with the source of each. A link that two sources give SHALL be one
link that carries both.

#### Scenario: the chain is printed {#testing/FR-12203/S1}
- **GIVEN** a test that calls `A.one`, where `A.one` finds `B` through a declared finder, and a change to `B.run`
- **WHEN** `mix gatehouse.affected --explain` selects the test
- **THEN** it prints the link to `A.one` as `compiler` and the link to `B` as `declared`

#### Scenario: two sources give one link {#testing/FR-12203/S2}
- **GIVEN** a link that the compiler and a recorded run both give
- **WHEN** the links are listed
- **THEN** it is listed once, with `compiler` and `recorded`

### Requirement: `testing/FR-12204` - code found at run time or by name is declared

Library code that looks for modules by what they are SHALL ask one finder,
`Lagrange.Discovery.modules/1`, with a literal behaviour or exported function.
The graph SHALL link the calling function to each module of the graph that has
that behaviour or function, and to no other. A module SHALL mark itself as a
finder with a persisted attribute, so a product can have its own. A string
that names a Mix task SHALL link to the task where the code runs it or where
it stands in a test file; a table of gate steps SHALL link to no task, and
running one of its steps by a literal name SHALL link to the task of that
step. A generator's template SHALL link the generator to each module and
function of the graph the template names. A string in a test file that is or
holds the full name of a module SHALL link to that module.

#### Scenario: a finder links what it asks for {#testing/FR-12204/S1}
- **GIVEN** three fixture modules, two of which export `__routes__/0`, and a function that calls the finder with `exports: {:__routes__, 0}`
- **WHEN** the links are built
- **THEN** the function links to those two modules and not to the third

#### Scenario: one step of a table {#testing/FR-12204/S2}
- **GIVEN** a table of two gate steps that run tasks `x` and `y`, and a test that runs the step of `x` by name
- **WHEN** the links are built
- **THEN** the test reaches the task `x` and does not reach the task `y`

#### Scenario: a generator's template {#testing/FR-12204/S3}
- **GIVEN** a generator whose template calls `Installer.run/1`, and a test of the generator
- **WHEN** `Installer.run/1` changes
- **THEN** the test is selected

#### Scenario: the finder at run time {#testing/FR-12204/S4}
- **GIVEN** loaded applications in which two modules have the behaviour `Listener`
- **WHEN** `Lagrange.Discovery.modules(behaviour: Listener)` runs
- **THEN** it returns those two modules, each once, in a stable order

### Requirement: `testing/FR-12205` - what the graph cannot follow is widened for one file or listed

A source file with no usable compiler record SHALL reach every file of its
module closure of `testing/FR-001`, and every other file SHALL keep its
function-level links. `--explain` SHALL name the file and the reason. A
function that lists loaded modules outside a finder, or that evaluates text
that is no literal, SHALL be listed by `mix gatehouse.reach --unresolved` with
its file and line, and the count SHALL be printed by `--stats`. Such a place
SHALL NOT widen a selection by itself. A missing record SHALL NOT stop a
selection.

#### Scenario: one file with no record {#testing/FR-12205/S1}
- **GIVEN** a fixture of files `a.ex`, `b.ex` and `c.ex` with a record for all but `b.ex`
- **WHEN** the closure of a test that reaches all three is computed
- **THEN** `b.ex` links to all of each module it names, `a.ex` and `c.ex` link by function, and `--explain` prints `b.ex` with `no compiler record`

#### Scenario: modules listed outside a finder {#testing/FR-12205/S2}
- **GIVEN** a function that filters `:code.all_loaded()`
- **WHEN** `mix gatehouse.reach --unresolved` runs
- **THEN** it prints the function's file and line, and the closure of a test that calls it is the same as without that line

### Requirement: `testing/FR-12206` - a recorded test run adds a missing link and never removes one

`mix gatehouse.reach --against-runs` SHALL compare the closure of each test
file with the repository modules the coverage record of `testing/FR-1381`
holds for it. For a module that ran and that the closure does not hold, it
SHALL run the test file alone and SHALL count the link as missing only when
the module runs again. It SHALL print each missing link and, with `--write`,
SHALL add it to the file of recorded links. The graph SHALL hold each recorded
link with the source `recorded`. A module that a run did not execute SHALL
remove no link and SHALL deselect no test. A recorded link SHALL be printed
as one to delete when another source gives all of its module.

#### Scenario: a link the graph lacks {#testing/FR-12206/S1}
- **GIVEN** a coverage record in which test `t` ran module `M`, a closure of `t` without `M`, and a run of `t` alone that runs `M`
- **WHEN** `--against-runs --write` runs
- **THEN** it prints `t` and `M`, adds the row, and a later change to `M` selects `t` with the source `recorded`

#### Scenario: a module that another test ran {#testing/FR-12206/S2}
- **GIVEN** the record of S1 and a run of `t` alone that does not run `M`
- **WHEN** `--against-runs --write` runs
- **THEN** it adds no row and counts no missing link

#### Scenario: a linked module that did not run {#testing/FR-12206/S3}
- **GIVEN** a closure of `t` that holds `N` and a coverage record in which `t` never ran `N`
- **WHEN** `N` changes
- **THEN** `t` is selected

#### Scenario: a recorded link a rule now gives {#testing/FR-12206/S4}
- **GIVEN** a recorded link from `t` to `M`, and a rule that now links `t` to `M`
- **WHEN** `--against-runs` runs
- **THEN** it prints the row as one to delete

### Requirement: `testing/FR-12207` - a rule of the graph has an example, a recorded miss and a size limit

Each rule that derives a link SHALL have one small fixture whose links are
written by hand, and SHALL name the test file and the module of the recorded
miss it fixes, or say that it moved from an existing reader. A test SHALL fail
for a rule that lacks either. `mix gatehouse.reach --stats --base REF` SHALL
print, for each package, the mean and the median number of tests selected per
changed library file at `REF` and in the tree, and SHALL exit non-zero when
the mean of a package rises by more than 5 %.

#### Scenario: a rule with no example {#testing/FR-12207/S1}
- **GIVEN** a list of rules in which one names no fixture and one names no miss
- **WHEN** the rules are checked
- **THEN** both are named with what they lack

#### Scenario: a rule that widens too much {#testing/FR-12207/S2}
- **GIVEN** a base at which a package selects a mean of 100 tests per changed file
- **WHEN** `--stats --base` runs on a tree where the mean is 105, and on one where it is 106
- **THEN** the first exits 0 and the second exits non-zero and names the package

### Requirement: `testing/FR-12208` - each question about calls is answered from the one graph

The node closure of `testing/FR-1296`, the callers of `testing/FR-305`, the
calls of `verification/FR-9162`, the doctest calls and the compile edges of
`platform/FR-064` SHALL be read from the compiler records of
`testing/FR-12202`. A reader that has moved SHALL leave no second reader of the
same fact in the packages. A move SHALL give the same answer on the
repository as the reader it replaces, and each difference SHALL be recorded
with the code that shows which of the two is right. A compiled package with no
compiler events, such as a dependency's, SHALL still be readable from its
bytecode alone.

#### Scenario: bytecode with no events {#testing/FR-12208/S1}
- **GIVEN** a fixture package compiled without the tracer
- **WHEN** its callers are read
- **THEN** its remote calls, captures, local calls, `{Module, :name, args}` tuples and Ash builder actions are those `testing/FR-305` and `testing/FR-1256` name

#### Scenario: one reader of bytecode {#testing/FR-12208/S2}
- **GIVEN** the source files of the packages after the last move
- **WHEN** they are searched for a read of a module's `debug_info`
- **THEN** only the reader of the compiler records holds one
