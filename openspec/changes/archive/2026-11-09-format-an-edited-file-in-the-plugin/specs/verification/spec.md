## ADDED Requirements

### Requirement: `verification/FR-1161` - an edited Elixir file is formatted

The plugin's `PostToolUse` hook for `Edit`, `Write` and `MultiEdit` SHALL run `mix format` on an edited `.ex`, `.exs`, `.heex` or `.leex` file that lies under a directory holding `.gatehouse.exs`, from that directory, with the deps and build paths its checkout's stamp records (`verification/FR-1051`). It SHALL run nothing for any other file, SHALL compile and test nothing, and SHALL exit 0 whether or not the format succeeds, reporting a failure on stderr.

#### Scenario: an Elixir file is formatted {#verification/FR-1161/S1}
- **GIVEN** a gated checkout and a `mix` stub that records its arguments and working directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout
- **THEN** the stub ran `format` with that file from the checkout root, and the hook exited 0

#### Scenario: another file type is skipped {#verification/FR-1161/S2}
- **GIVEN** the checkout and stub of S1
- **WHEN** the hook receives an edit to a `.md` file of that checkout
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: a file outside a gated root is skipped {#verification/FR-1161/S3}
- **GIVEN** an `.ex` file under no directory holding `.gatehouse.exs`
- **WHEN** the hook receives an edit to it
- **THEN** the stub did not run, and the hook exited 0

#### Scenario: the stamp's deps path is used {#verification/FR-1161/S4}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory
- **WHEN** the hook receives an edit to an `.ex` file of that checkout from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: a format failure does not block {#verification/FR-1161/S5}
- **GIVEN** a stub whose `format` exits 1 with a message
- **WHEN** the hook receives an edit to an `.ex` file of the checkout
- **THEN** the hook exited 0 and the message is on stderr
