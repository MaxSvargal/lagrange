## ADDED Requirements

### Requirement: `testing/FR-1050` - a gate run lists the repository once

Within one gate run, the steps that run in the gate's VM SHALL share one
listing of the repository's files and one diff against the base, each
read by a single `git` process. A step that scans a directory SHALL
filter the shared listing by the directory's prefix and SHALL report the
findings it reported when it listed the directory itself.

#### Scenario: one listing for every scanner {#testing/FR-1050/S1}
- **GIVEN** a fixture repository with three packages, a tracked file, an untracked file and an ignored file in each, and a `git` on the PATH that counts its calls
- **WHEN** `source_rules`, `registries`, `dead_paths` and `package_surface` run in one gate run
- **THEN** `git ls-files` runs once and `git diff` runs at most once per argument list, and each step reports the findings it reports on `main`

#### Scenario: a nested repository is still its own {#testing/FR-1050/S2}
- **GIVEN** the fixture of S1 with a nested git repository under one package
- **WHEN** the steps of S1 run
- **THEN** the nested repository's files are listed as they are on `main`

### Requirement: `testing/FR-1051` - the text step skips a file with no Cyrillic byte

The `text` step SHALL split into lines and match only the files that
hold a UTF-8 lead byte of a Cyrillic block it checks, and SHALL report
the findings it reports on `main` for every file.

#### Scenario: same findings, fewer reads {#testing/FR-1051/S1}
- **GIVEN** a fixture tree with an ASCII file, a file with Cyrillic on line 3, a file with a non-Cyrillic multibyte character, and a binary file
- **WHEN** the `text` step runs
- **THEN** it reports the Cyrillic file at line 3 and nothing else, as on `main`, and the line matcher runs on that file only
