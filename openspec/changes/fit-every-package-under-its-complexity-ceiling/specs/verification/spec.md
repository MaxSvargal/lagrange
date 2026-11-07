## ADDED Requirements

### Requirement: `verification/FR-1145` - a package with no complexity row gets its first row from the tool

A package directory under the `complexity:` `packages:` glob whose `lib`
holds source and which has no `complexity.ceiling` SHALL get one from
`mix gatehouse.complexity --write`, with one row for each of the six
measures at its current value, never above it. A first row SHALL carry no
comment on any row and SHALL NOT be written by hand. A row already present
SHALL be left to the lowering rules of `verification/FR-1090`; a second
write with nothing to lower SHALL write no path.

#### Scenario: a package with no file {#verification/FR-1145/S1}
- **GIVEN** a fixture project with a package `p` whose `lib` holds one module of 410 lines and no `complexity.ceiling`
- **WHEN** `mix gatehouse.complexity --write` runs
- **THEN** `p/complexity.ceiling` holds the six rows with `modules_over_400 1`, and the next `mix gatehouse.complexity` prints no finding for `p`

#### Scenario: a first row is at the measure and says nothing more {#verification/FR-1145/S2}
- **GIVEN** the file of S1
- **WHEN** its rows are read
- **THEN** each of the six rows equals the measure of `p` and no line holds a comment

#### Scenario: a second write changes nothing {#verification/FR-1145/S3}
- **GIVEN** the project after S1
- **WHEN** `mix gatehouse.complexity --write` runs again
- **THEN** it writes no path and `p/complexity.ceiling` is byte for byte what it was

### Requirement: `verification/FR-1146` - the complexity write can be scoped to one package

`mix gatehouse.complexity --write --package DIR` SHALL write the
`complexity.ceiling` of the package directory DIR only, by the rules of
`verification/FR-1145` and `verification/FR-1090`, and SHALL leave every
other package's file as it was. A DIR that is not a package directory under
the `packages:` glob SHALL exit 1 naming the glob, having written nothing.
Without `--package` the write SHALL cover every package as before.

#### Scenario: one package {#verification/FR-1146/S1}
- **GIVEN** two packages `a` and `b`, each with source and no ceiling file
- **WHEN** `mix gatehouse.complexity --write --package packages/a` runs
- **THEN** `packages/a/complexity.ceiling` exists and `packages/b/complexity.ceiling` does not

#### Scenario: another package's rows stay {#verification/FR-1146/S2}
- **GIVEN** a package `b` whose row is more than two bands above its measure
- **WHEN** `mix gatehouse.complexity --write --package packages/a` runs
- **THEN** `packages/b/complexity.ceiling` is byte for byte what it was

#### Scenario: not a package {#verification/FR-1146/S3}
- **WHEN** `mix gatehouse.complexity --write --package docs` runs
- **THEN** it exits 1 naming the `packages:` glob, and no file was written

#### Scenario: no scope writes all {#verification/FR-1146/S4}
- **GIVEN** the packages of S1
- **WHEN** `mix gatehouse.complexity --write` runs
- **THEN** both packages have their files

### Requirement: `verification/FR-1147` - the Claude directory is read in one place

`Gatehouse.ClaudeDir.path/1` SHALL return the user's Claude directory: the
value of `CLAUDE_CONFIG_DIR` in the environment it is given (the process
environment by default) when that value is not empty, else `.claude` under
the user's home. An empty value SHALL count as unset. No module of the
`gatehouse`, `gatehouse_openspec` or `lagrange_loop` package other than
`Gatehouse.ClaudeDir` SHALL read `CLAUDE_CONFIG_DIR`, and each SHALL ask it
for the directory. `Gatehouse.ClaudeDir` SHALL read the variable through
`Gatehouse.Env` (`verification/FR-1148`).

#### Scenario: unset {#verification/FR-1147/S1}
- **GIVEN** an environment with no `CLAUDE_CONFIG_DIR`
- **WHEN** `Gatehouse.ClaudeDir.path/1` is called with it
- **THEN** it returns `.claude` under the home directory

#### Scenario: set {#verification/FR-1147/S2}
- **GIVEN** an environment with `CLAUDE_CONFIG_DIR=/tmp/c`
- **WHEN** `Gatehouse.ClaudeDir.path/1` is called with it
- **THEN** it returns `/tmp/c`

#### Scenario: empty is unset {#verification/FR-1147/S3}
- **GIVEN** an environment with `CLAUDE_CONFIG_DIR` set to the empty string
- **WHEN** `Gatehouse.ClaudeDir.path/1` is called with it
- **THEN** it returns `.claude` under the home directory

#### Scenario: one reader {#verification/FR-1147/S4}
- **GIVEN** the three packages' `lib` trees
- **WHEN** `Gatehouse.Complexity.measure/1` lists their environment variables
- **THEN** `CLAUDE_CONFIG_DIR` appears for none of the three packages, and no `lib` file other than `claude_dir.ex` and `env.ex` of `gatehouse` holds the name as a literal in a call

### Requirement: `verification/FR-1148` - the gatehouse reads its environment through one table

`Gatehouse.Env` SHALL hold one table of the environment variables the
`gatehouse` package reads, giving for each a key, its name, who sets it (the
operator, a parent process, the gate itself) and its effect.
`Gatehouse.Env.get/2` SHALL take a key of the table and an environment map
(the process environment by default) and return the value under that key's
name, or `nil`; a key not in the table SHALL fail with a function clause
error. No module of the package other than `Gatehouse.Env` SHALL read the
process environment under a literal name. The README of the package SHALL
hold a section `## Environment` with one row for each name in the table.
`Gatehouse.EnvSurface.check/1` SHALL compare the README rows with the table
and scan the package's `lib` for a read of the process environment under a
literal name outside `Gatehouse.Env`, and the package's tests SHALL fail
when it returns an error, naming each name in the table and not in the
README, each in the README and not in the table, and each read outside the
table. A variable SHALL be dropped from the table only by a requirement that
changes the behaviour it controlled.

#### Scenario: the table, the README and the reads agree {#verification/FR-1148/S1}
- **GIVEN** the `gatehouse` package at head
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns `:ok`, and the table holds the twelve names the complexity measure counted before this change, each with a README row

#### Scenario: a read outside the table {#verification/FR-1148/S2}
- **GIVEN** a fixture package whose `lib` reads `System.get_env("FOO_BAR")` outside a module named `Gatehouse.Env`
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns an error naming `FOO_BAR` as read outside the table

#### Scenario: a README row nobody holds {#verification/FR-1148/S3}
- **GIVEN** a fixture package whose README lists `OLD_KNOB` and whose table does not
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns an error naming `OLD_KNOB` as in the README and not in the table

#### Scenario: the reader answers from the map it is given {#verification/FR-1148/S4}
- **GIVEN** the key of `GATEHOUSE_HEAP_CAP` and the maps `%{"GATEHOUSE_HEAP_CAP" => "512"}` and `%{}`
- **WHEN** `Gatehouse.Env.get/2` is called with each
- **THEN** it returns `"512"` for the first and `nil` for the second, and with no map it answers from the process environment

### Requirement: `verification/FR-1149` - the limits report can list only what a diff made worse

`mix gatehouse.limits --diff [--base REF]` SHALL list each complexity row
of a package the diff of HEAD against the base (`Gatehouse.Base` by
default) touches whose measure at HEAD is above its row at the base (a
package with no row at the base has the row 0) and above its measure at the
base. The row is read at the base, so an edit of the row in the diff never
clears a line. Each line SHALL name the package, the row key, the base and
head counts, the row and the counted files the diff touched. A package
absent at the base, a package whose measure did not rise and a package
whose measure fits its row at the base SHALL NOT be listed. With at least
one line the command SHALL exit 1; with none it SHALL
print `limits: no limit got worse` and exit 0. A REF that does not resolve
SHALL exit 1 naming it. The report without `--diff` SHALL stay as
`verification/FR-1092` says and never fail.

#### Scenario: growth past the row {#verification/FR-1149/S1}
- **GIVEN** a package with row `modules_over_400 1` and one module over 400 lines on the base, and a diff that grows a second module from 390 to 410 lines
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 1 with a line naming the package, `modules_over_400`, base 1, head 2, row 1 and the second module's path

#### Scenario: an old overrun the diff did not touch {#verification/FR-1149/S2}
- **GIVEN** the same package over its row on the base, and a diff that edits a file of another package only
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 0 and prints `limits: no limit got worse`

#### Scenario: an overrun that fell {#verification/FR-1149/S3}
- **GIVEN** a package with two modules over 400 lines on the base and row 1, and a diff that splits one
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 0 and lists nothing for that package

#### Scenario: a new package {#verification/FR-1149/S4}
- **GIVEN** a diff that adds a package with a 410-line module and no ceiling file
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 0 and lists nothing for that package

#### Scenario: an edited row does not clear the line {#verification/FR-1149/S5}
- **GIVEN** the growth of S1 and a diff that also edits the package's `complexity.ceiling` to `modules_over_400 2`
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 1 with the line of S1, naming row 1, the base's

#### Scenario: no such base {#verification/FR-1149/S6}
- **WHEN** `mix gatehouse.limits --diff --base no-such-ref` runs
- **THEN** it exits 1 naming `no-such-ref`
