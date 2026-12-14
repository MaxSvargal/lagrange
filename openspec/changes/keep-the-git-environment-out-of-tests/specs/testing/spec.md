## ADDED Requirements

### Requirement: `testing/FR-9160` - a package test inherits no git location from its caller

Every package test VM SHALL delete `GIT_DIR`, `GIT_WORK_TREE`,
`GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_OBJECT_DIRECTORY`,
`GIT_ALTERNATE_OBJECT_DIRECTORIES` and `GIT_PREFIX` from its environment
before its first test, through the one helper the test recorder calls, so a
`git` a test runs acts only on the repository its arguments or its directory
name.

#### Scenario: a bare init under a caller's GIT_DIR stays in its own directory {#testing/FR-9160/S1}
- **GIVEN** a caller repository and the seven variables set to point at it, as
  a git hook or a `git -C` wrapper passes them to a child
- **WHEN** a test VM started with that environment runs the helper, then a
  path-less `git init --bare` in an empty directory
- **THEN** none of the seven variables is set, the empty directory holds the
  new repository, and the caller's `core.bare` is still `false`, where without
  the helper the same init under `GIT_DIR` alone sets it to `true`

### Requirement: `testing/FR-9161` - a test names the path of every bare repository it creates

The test-hygiene rows SHALL report, in a test file, a `git init --bare` given
as an argument list, a `~w` word list or shell text that holds only flags and
no path, naming the file, the line and `git init --bare -b main PATH` as the
form to use. A bare init that names a path SHALL pass.

#### Scenario: a path-less bare init is reported {#testing/FR-9161/S1}
- **GIVEN** a test file with `["init", "-q", "--bare", "-b", "main"]`,
  `~w(init --bare -b main)`, `git init --bare -b main` in a shell heredoc and
  `System.cmd("git", ["init", "--bare", "-b", "main"], cd: dir)`
- **WHEN** the hygiene rows read it
- **THEN** they report each of those lines with `git init --bare -b main PATH`

#### Scenario: a bare init with a path passes {#testing/FR-9161/S2}
- **GIVEN** a test file with `["init", "-q", "--bare", "-b", "main", origin]`,
  `git init --bare -b main "$remote"`, `~w(init --bare -b main origin.git)` and
  a non-bare `["init", "-q", "-b", "main"]`
- **WHEN** the hygiene rows read it
- **THEN** they report nothing
