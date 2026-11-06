## ADDED Requirements

### Requirement: `verification/FR-1145` - a package with no complexity row gets its first row from the tool

A package directory under the `complexity:` `packages:` glob whose `lib`
holds source and which has no `complexity.ceiling` SHALL get one from
`mix gatehouse.complexity --write`, with one row for each of the six
measures at its current value. A first row SHALL need no `# change:` tail
(`verification/FR-1093`) and SHALL NOT be written by hand. A row already
present SHALL be left to the lowering rules of `verification/FR-1090`; a
second write with nothing to lower SHALL write no path.

#### Scenario: a package with no file {#verification/FR-1145/S1}
- **GIVEN** a fixture project with a package `p` whose `lib` holds one module of 410 lines and no `complexity.ceiling`
- **WHEN** `mix gatehouse.complexity --write` runs
- **THEN** `p/complexity.ceiling` holds the six rows with `modules_over_400 1` and no tail, and the next `mix gatehouse.complexity` prints no finding for `p`

#### Scenario: a first row needs no tail {#verification/FR-1145/S2}
- **GIVEN** the file of S1 committed on a branch whose base has no such file
- **WHEN** the raise check of `verification/FR-1093` runs over that diff
- **THEN** it reports no finding for `p/complexity.ceiling`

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
`Gatehouse.ClaudeDir` SHALL read `CLAUDE_CONFIG_DIR` from the process
environment, and each SHALL ask it for the directory.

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
- **THEN** `CLAUDE_CONFIG_DIR` appears for `gatehouse` and for no other package, and `gatehouse_openspec` reads none

### Requirement: `verification/FR-1148` - the gatehouse lists the environment variables it reads

The README of the `gatehouse` package SHALL hold a section `## Environment`
with one table row for each environment variable the package reads, giving
its name, who sets it (the operator, a parent process, the gate itself) and
its effect. `Gatehouse.EnvSurface.check/1` SHALL compare the names in that
table with the names `Gatehouse.Complexity.measure/1` counts for the
package, and the package's tests SHALL fail when the two differ, naming
each variable read and not listed and each listed and no longer read. A
variable SHALL be dropped from the package only by a requirement that
changes the behaviour it controlled.

#### Scenario: the table equals the reads {#verification/FR-1148/S1}
- **GIVEN** the `gatehouse` package at head
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns `:ok`, and the table holds all twelve names the complexity measure counts

#### Scenario: a read nobody listed {#verification/FR-1148/S2}
- **GIVEN** a fixture package whose `lib` reads `System.get_env("FOO_BAR")` and whose README table lists nothing
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns an error naming `FOO_BAR` as read and not listed

#### Scenario: a row nobody reads {#verification/FR-1148/S3}
- **GIVEN** a fixture package whose README table lists `OLD_KNOB` and whose `lib` no longer reads it
- **WHEN** `Gatehouse.EnvSurface.check/1` runs over it
- **THEN** it returns an error naming `OLD_KNOB` as listed and not read

### Requirement: `verification/FR-1149` - the limits report can list only what a diff made worse

`mix gatehouse.limits --diff [--base REF]` SHALL list each complexity row
of a package the diff of HEAD against the base (`Gatehouse.Base` by
default) touches whose measure at HEAD is above its row at HEAD and above
its measure at the base. Each line SHALL name the package, the row key,
the base and head counts, the row and the counted files the diff touched.
A package absent at the base, a package whose measure did not rise and a
package whose measure fits its row at HEAD SHALL NOT be listed, so a row
raised under `verification/FR-1093` lists nothing while the measure fits
it. With at least one line the command SHALL exit 1; with none it SHALL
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

#### Scenario: a decided raise {#verification/FR-1149/S5}
- **GIVEN** the growth of S1 and a diff that also raises the row to `2 # change: <id>`
- **WHEN** `mix gatehouse.limits --diff` runs
- **THEN** it exits 0 and lists nothing for that package

#### Scenario: no such base {#verification/FR-1149/S6}
- **WHEN** `mix gatehouse.limits --diff --base no-such-ref` runs
- **THEN** it exits 1 naming `no-such-ref`
