## ADDED Requirements

### Requirement: `deployment/FR-1623` - the lane gate runs named test files

`lagrange-lane-gate REPO files:PATH[:LINE][,PATH[:LINE]...]` SHALL take a
bundle on standard input or `--commit=SHA`, and SHALL take the same seats,
load floor, `--wait`, wall time and verdict lines as a precommit: it is a
light gate. Each PATH SHALL be a relative path of a `*_test.exs` file under a
`test/` directory of the tree, with an optional numeric `:LINE`; any other
list SHALL be refused with exit 2 before a seat is taken. In the seat it
SHALL fetch the deps quietly (the last 20 lines of that output when it
fails), then run `MIX_ENV=test mix test` with exactly the named files, once
per directory that holds a file's first `test/`, in the files' order, each
file relative to that directory and with the tree's `deps/` when that
directory has none. Of the runs' output it SHALL print only each ExUnit
failure block, the last 20 lines of a directory whose run printed no test
summary, and one line `files: T tests, F failures in D directories, exit S`,
and it SHALL exit with the last non-zero status of those runs, else 0.

#### Scenario: the named files run in their directories {#deployment/FR-1623/S1}
- **GIVEN** a bundle of a tree with `packages/a/test/ok_test.exs`, `packages/a/test/fail_test.exs` and `test/boom_test.exs`, a seat with a stub `mix`
- **WHEN** `files:packages/a/test/ok_test.exs,packages/a/test/fail_test.exs:5,test/boom_test.exs` runs
- **THEN** the stub runs `mix test test/ok_test.exs test/fail_test.exs:5` in `packages/a` with the tree's deps and `mix test test/boom_test.exs` in the tree, both with `MIX_ENV=test`, and the gate prints its seat line and exits 1

#### Scenario: only failures and one summary line are printed {#deployment/FR-1623/S2}
- **GIVEN** the same tree, one failing test and one file that does not compile
- **WHEN** the files gate runs them
- **THEN** the output holds the failure block, the compile error with `files: . printed no test summary`, and exactly one line `files: 3 tests, 1 failures in 2 directories, exit 1`, and no deps or `Finished in` lines; a green run prints no compile warnings and ends with `exit 0`

#### Scenario: a list that is not test files inside the tree is refused {#deployment/FR-1623/S3}
- **GIVEN** the lists ``, `a,,b`, a glob, `lib/a.ex`, `../a/test/x_test.exs`, `/abs/test/x_test.exs`, `src/x_test.exs` and `test/x_test.exs:five`
- **WHEN** each runs as a files gate
- **THEN** each exits 2 with its reason, prints no seat line, and no `mix` runs
