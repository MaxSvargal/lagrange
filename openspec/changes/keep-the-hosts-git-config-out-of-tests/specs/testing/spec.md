## ADDED Requirements

### Requirement: `testing/FR-1442` - a test names the branch of every repository it creates

The test-hygiene rows SHALL report, in a test file, a `git init` given as an
argument list, a `~w` word list or shell text that names neither `-b` nor
`--initial-branch`, naming the file, the line and `git init -b main` as the
form to use. A line that names the branch SHALL pass.

#### Scenario: an init without a branch is reported {#testing/FR-1442/S1}
- **GIVEN** a test file with `System.cmd("git", ["init", "-q"], cd: dir)` on
  line 2, `git!(dir, ~w(init -q --bare))` on line 3 and `git init -q` in a
  shell heredoc on line 5
- **WHEN** the hygiene rows read it
- **THEN** they report lines 2, 3 and 5 with `git init -b main`

#### Scenario: an init with a branch passes {#testing/FR-1442/S2}
- **GIVEN** a test file with `["init", "-q", "-b", "main"]`,
  `~w(init --initial-branch=main)` and `["init", "api_retry", "result"]`
- **WHEN** the hygiene rows read it
- **THEN** they report nothing

### Requirement: `testing/FR-1443` - a package test reads no host git configuration

Every package test VM SHALL start each `git` it runs with the system git
configuration ignored and the user and XDG files replaced by one file the
platform ships, which sets only an author and committer identity and `main`
as the branch a new repository starts on, so the host's git configuration
cannot change a test's result. A repository's own config and a `-c` option
SHALL still override that identity.

#### Scenario: a test's repository sees only its own config {#testing/FR-1443/S1}
- **GIVEN** a package test VM started by its test helper on a host whose
  global or system git config sets any key
- **WHEN** a test creates a repository and lists `git config --list
  --show-origin`, then commits with no identity of its own
- **THEN** every listed key comes from the shipped file or the repository's
  own config, the repository starts on `main`, and the commit succeeds
