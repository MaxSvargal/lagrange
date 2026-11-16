## ADDED Requirements

### Requirement: `coding-loop/FR-452` - the loop formats a turn's changes before its gate

After a coder turn and before the gate check that follows it, the runner
SHALL run the project's `mix format` on the files the turn changed that
the formatter's inputs match, in the run's worktree with the turn's
environment and a 120 s timeout, and SHALL record one `preformat` event
with the files it passed, the files `mix format` rewrote and its exit. A
non-zero exit or a timeout SHALL NOT stop the run: the gate check runs
and reports as it would have. A turn that changed no matching file SHALL
run no `mix format`.

#### Scenario: an unformatted change passes the gate's format step {#coding-loop/FR-452/S1}
- **GIVEN** a stand-in turn that writes one unformatted `.ex` file and one `.md` file, and a stand-in gate that fails when `mix format --check-formatted` fails
- **WHEN** the runner checks the turn
- **THEN** the `.ex` file is formatted before the gate runs, the gate passes, and the `preformat` event names one file passed and one rewritten

#### Scenario: a file the formatter cannot parse reaches the gate {#coding-loop/FR-452/S2}
- **GIVEN** a stand-in turn that writes an `.ex` file with a syntax error
- **WHEN** the runner checks the turn
- **THEN** the `preformat` event records a non-zero exit, the gate check runs, and its format finding names that file

#### Scenario: a turn with no Elixir change runs no formatter {#coding-loop/FR-452/S3}
- **GIVEN** a stand-in turn that changes only a `.md` file and a `mix` on the PATH that records its calls
- **WHEN** the runner checks the turn
- **THEN** no `mix format` call is recorded and no `preformat` event is written
