## ADDED Requirements

### Requirement: `coding-loop/FR-387` - a loop process holds the few loop-database connections its role needs

A loop process SHALL start the loop database's repository with a pool
sized for its role, whatever pool the repository's library defaults
to: two connections for a loop run, four for the watch and two for
any other `mix lagrange.loop` command.

#### Scenario: a loop run holds two connections {#coding-loop/FR-387/S1}
- **GIVEN** a `mix lagrange.loop run <change> --loop <id>` process
- **WHEN** six of its queries wait on the loop database at once
- **THEN** two backends answer them, and the cluster lists two sessions under its name

#### Scenario: the watch holds four and a one-off command two {#coding-loop/FR-387/S2}
- **GIVEN** a `mix lagrange.loop watch` process and a `mix lagrange.loop status` process
- **WHEN** six queries of each wait on the loop database at once
- **THEN** four backends answer the watch's and two the command's

### Requirement: `coding-loop/FR-388` - a loop process names itself to the database

Every session a loop process opens on the loop database SHALL carry
an `application_name` that names its holder:
`lagrange-loop:run:<loop>:<first change>` for a run,
`lagrange-loop:watch:<repository>` for the watch and
`lagrange-loop:<command>:<repository>` for any other command, cut to
the 63 bytes PostgreSQL keeps.

#### Scenario: each holder is named {#coding-loop/FR-388/S1}
- **GIVEN** a run of loop `04748f36` on changes `close-the-gap` and `and-another`, the watch and `mix lagrange.loop gc`, in a checkout named `<repository>`
- **WHEN** each reads its own `application_name`
- **THEN** they read `lagrange-loop:run:04748f36:close-the-gap`, `lagrange-loop:watch:<repository>` and `lagrange-loop:gc:<repository>`, and a run on a change name too long for 63 bytes reads the first 63 bytes of its name and still connects
