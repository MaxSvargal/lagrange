## MODIFIED Requirements

### Requirement: `verification/FR-1101` - the pre-commit hook formats what is staged

The `pre-commit` hook gatehouse ships SHALL run the project's formatter
once over the staged Elixir source files whose working copy equals their
staged copy, and SHALL stage the result. It SHALL NOT format or stage a
file with unstaged edits; when such a file is not formatted, it SHALL
refuse the commit and name the commands that format and stage it. When
the formatter cannot load a plugin its configuration names for a staged
file, the hook SHALL refuse the commit, naming each such file and the
plugin, SHALL give `mix compile` as the fix, and SHALL stage nothing and
start no compile. With no Elixir source file staged it SHALL exit 0
without starting `mix`.

#### Scenario: a fully staged file is formatted {#verification/FR-1101/S1}
- **GIVEN** a fixture Mix project with the shipped hooks and a staged, unformatted `lib/a.ex` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is made and the committed `lib/a.ex` passes `mix format --check-formatted`

#### Scenario: unstaged edits are never staged {#verification/FR-1101/S2}
- **GIVEN** the fixture of S1 with an unformatted `lib/b.ex` staged and a further edit to it left unstaged
- **WHEN** it commits
- **THEN** the commit is refused, the index and the working copy of `lib/b.ex` are as they were, and the refusal names `mix format lib/b.ex` and `git add lib/b.ex`

#### Scenario: no Elixir file, no mix {#verification/FR-1101/S3}
- **GIVEN** the fixture of S1 with only a Markdown file staged and a `mix` on the PATH that records its calls
- **WHEN** it commits
- **THEN** the commit is made and `mix` was not started

#### Scenario: a formatter plugin that is not compiled {#verification/FR-1101/S4}
- **GIVEN** the fixture of S1 whose `.formatter.exs` names a plugin from a path dependency, with no dev build, and a staged `lib/c.ex` with no unstaged edits
- **WHEN** it commits
- **THEN** the commit is refused naming `lib/c.ex`, the plugin and `mix compile`, HEAD and the index are as they were, and no `_build` directory exists
