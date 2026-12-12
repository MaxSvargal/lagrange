## ADDED Requirements

### Requirement: `testing/FR-9166` - a commit guard reads the tree without compiling it

`mix gatehouse.step NAME` for a guard of a commit (`readonly`,
`test_integrity` and `task_ledger`, `testing/FR-1033`, `testing/FR-2063`)
SHALL load the code paths of the build the checkout already holds, without
checking or compiling the project or its dependencies, and SHALL read the
tree's files as data. It SHALL run its VM on the seat's scheduler share
(`testing/FR-1284`). When that build holds no compiled Gatehouse, the guard
SHALL compile as before, run, and print one line
`gatehouse.step NAME: compiled N files in S s before the guard`. A guard
SHALL never pass without running.

#### Scenario: a guard on a built checkout compiles nothing {#testing/FR-9166/S1}
- **GIVEN** a checkout whose build holds Gatehouse and whose tree has a changed `lib/` file and a moved `mix.lock` since that build
- **WHEN** `mix gatehouse.step readonly --format json` runs there
- **THEN** the guard's verdict is printed, no file under the build changes its mtime, and no "compiled" line is printed

#### Scenario: a guard with no built Gatehouse compiles and says so {#testing/FR-9166/S2}
- **GIVEN** a checkout with no build
- **WHEN** `mix gatehouse.step test_integrity --format json` runs there
- **THEN** the guard runs and gives its verdict, and stderr holds `gatehouse.step test_integrity: compiled N files in S s before the guard` with N above 0
