## ADDED Requirements

### Requirement: `verification/FR-1290` - the pre-commit hook formats only the formatter's inputs

Of the staged files `verification/FR-1101` names, the `pre-commit` hook
gatehouse ships SHALL format, check and stage only those the project's
formatter inputs match: the files `mix format` with no file argument
would format, by the root `.formatter.exs` and the formatter files its
`subdirectories` name. It SHALL commit every other staged file byte for
byte as staged, with no refusal and no line in its output, in a merge
commit as in any other. When no staged file is an input, it SHALL exit 0
without starting `mix`. Membership SHALL be decided without loading the
Mix project, so the check starts no compile.

#### Scenario: a staged file outside the inputs is left unchanged {#verification/FR-1290/S1}
- **GIVEN** a fixture Mix project with the shipped hooks, a `.formatter.exs` whose inputs are `*.exs` and `lib/**/*.ex`, a `mix` on the PATH that records its calls, and a staged, unformatted `openspec/changes/c/contract/a_test.exs` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is made, the committed `openspec/changes/c/contract/a_test.exs` equals its staged copy byte for byte, the hook's output does not name it, and `mix` was not started

#### Scenario: an input file is still formatted {#verification/FR-1290/S2}
- **GIVEN** the fixture of S1 whose `.formatter.exs` also names `priv/*/migrations` in `subdirectories`, with a `priv/repo/migrations/.formatter.exs` whose inputs are `*.exs`, and staged, unformatted `lib/a.ex`, `priv/repo/migrations/1_a.exs` and `openspec/changes/c/contract/a_test.exs`, none with unstaged edits
- **WHEN** it commits
- **THEN** the committed `lib/a.ex` and `priv/repo/migrations/1_a.exs` pass `mix format --check-formatted`, the committed contract test equals its staged copy byte for byte, and the one recorded `mix format` call names `lib/a.ex` and `priv/repo/migrations/1_a.exs` and no other file

#### Scenario: a merge commit keeps a merged file outside the inputs {#verification/FR-1290/S3}
- **GIVEN** the fixture of S1 with a branch `side` that adds an unformatted `openspec/changes/c/contract/a_test.exs`, committed without hooks, and one further commit on `main`
- **WHEN** `git merge --no-ff --no-commit side` runs on `main` and then `git commit` concludes the merge
- **THEN** the merge commit is made with two parents and its `openspec/changes/c/contract/a_test.exs` equals the copy on `side` byte for byte

#### Scenario: a partly staged file outside the inputs is not refused {#verification/FR-1290/S4}
- **GIVEN** the fixture of S1 with an unformatted `openspec/changes/c/contract/a_test.exs` staged and a further edit to it left unstaged
- **WHEN** it commits
- **THEN** the commit is made with the staged copy byte for byte, the working copy keeps the unstaged edit, and the hook's output names no `mix format` command
