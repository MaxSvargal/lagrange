## ADDED Requirements

### Requirement: `coding-loop/FR-10143` - a library diff takes the standard reviewer, carries its stat and is read

A change whose diff against its base adds or changes a library file (a
path with a `lib/` segment ending in `.ex`) SHALL NOT be reviewed on
`light_reviewer:`; it SHALL take the entry `coding-loop/FR-2157` picks for
its tiers, `standard_reviewer:` for `gate`, `mechanical` and `standard`
work. The light reviewer SHALL stay for a diff of docs, specs, tests or
configuration only. The reviewer's prompt SHALL carry the diff's stat
(`git diff --stat`) above the diff. A review turn that answers `pass` on
a diff of N library files after fewer than N `Read` calls SHALL be taken
as `unknown`, with a finding naming both counts, so the review is asked
once more in a fresh session.

#### Scenario: a library file takes the standard reviewer and the stat {#coding-loop/FR-10143/S1}
- **GIVEN** a change of one `mechanical` and one `gate` task, radius `coupled`, whose diff writes `lib/c1.ex`
- **WHEN** the change is reviewed
- **THEN** the review runs on opus at medium, not on the light reviewer, and its prompt holds `Files changed:` followed by the stat line of `lib/c1.ex`

#### Scenario: a pass read less than its library files is asked again {#coding-loop/FR-10143/S2}
- **GIVEN** a change whose diff writes `lib/c1.ex` and `lib/c2.ex`, and a reviewer whose first turn answers `pass` after one `Read` and whose second answers `pass` after ten
- **WHEN** the change is reviewed
- **THEN** the reviewer is asked twice and the recorded verdict is `pass`

### Requirement: `coding-loop/FR-10144` - the reviewer judges code quality

The reviewer SHALL judge, after spec conformance, the code quality of
each library file of the diff, read in full, by the `lagrange-reviewer`
skill's `references/code-quality.md`: work the database can do done in
Elixir (a read followed by an `Enum` filter, count, sum, group, sort or
take; a count by `length` of a read; a loop of single reads or writes)
where a filter, aggregate, calculation, bulk action, upsert, identity,
check constraint or database default fits; an unbounded read of a growing
table on a command or tick path, or a new filter without its index; code
an existing module, helper, Spark DSL section, extension or macro
provides, a near copy, dead code, a module that could lose half its
lines; a macro where a function fits. Each finding SHALL name the file,
the line and the smaller fix, and SHALL block when it raises the cost of
a hot path or adds a copy. Only formatting SHALL be left to the gates.
The loop's reviewer prompt SHALL ask for this pass and name the
reference. The skill's evals SHALL hold a diff that reads whole tables
and filters them in Elixir, which the reviewer blocks, and the same
figures read through filtered queries and database counts, which it
passes.

#### Scenario: the loop's reviewer prompt asks for the code quality pass {#coding-loop/FR-10144/S1}
- **WHEN** a change that writes `lib/c1.ex` is reviewed
- **THEN** the reviewer's prompt names `references/code-quality.md` and the database-first findings
