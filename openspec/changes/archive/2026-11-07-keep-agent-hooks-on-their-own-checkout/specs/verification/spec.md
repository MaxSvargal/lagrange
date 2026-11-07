## ADDED Requirements

### Requirement: `verification/FR-1050` - the commit hook grades the repository the commit names

The plugin's `PreToolUse` hook on `Bash` SHALL find, for each `git`
invocation in the command whose subcommand is `commit`, the directory
that invocation commits in: its `-C` options applied in order, each
relative to the one before, as git applies them, and the tool input's
`cwd` when it has none. It SHALL grade each such directory's nearest
checkout holding a `.gatehouse.exs`, and SHALL pass a commit whose
directory has none, whatever the session's `cwd` holds. A command
naming no `git commit` SHALL pass without grading.

#### Scenario: a commit into another checkout {#verification/FR-1050/S1}
- **GIVEN** a session whose `cwd` is a directory with no `.gatehouse.exs`, and a gated fixture checkout W whose gate fails
- **WHEN** the hook receives `git -C W commit -m x`
- **THEN** it blocks with W's gate report

#### Scenario: the session's checkout is not graded for another's commit {#verification/FR-1050/S2}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and an ungated directory U
- **WHEN** the hook receives `git -C U commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: chained -C options {#verification/FR-1050/S3}
- **GIVEN** a gated fixture checkout at `R/w` whose gate fails
- **WHEN** the hook receives `git -C R -C w commit -m x`
- **THEN** it blocks with the gate report of `R/w`

### Requirement: `verification/FR-1051` - the post-edit test runs with its checkout's deps

The plugin's `SessionStart` hook SHALL record in its stamp, beside the
lock's hash and `MIX_ENV`, the `MIX_DEPS_PATH` and `MIX_BUILD_PATH` the
preparation ran with, or that none was set. The `PostToolUse` test hook
SHALL run `mix test` for an edited test file with the paths its
checkout's stamp records, and with its own environment unchanged when
the checkout holds no stamp.

#### Scenario: a recorded deps path {#verification/FR-1051/S1}
- **GIVEN** a checkout prepared with `MIX_DEPS_PATH` set to a fixture deps directory, and a `mix` stub that records its environment
- **WHEN** an edit to a test file of that checkout runs the hook from an environment without `MIX_DEPS_PATH`
- **THEN** the stub ran with `MIX_DEPS_PATH` set to the fixture deps directory

#### Scenario: no stamp {#verification/FR-1051/S2}
- **GIVEN** an unprepared checkout and the stub of S1
- **WHEN** the hook runs with `MIX_DEPS_PATH=/tmp/d` in its environment
- **THEN** the stub ran with `MIX_DEPS_PATH=/tmp/d`

### Requirement: `verification/FR-1052` - no hook guards paths by command text

The plugin SHALL ship no hook that refuses a tool call because a path
or a word appears in a command's text; the `readonly` step over the
diff (`verification/FR-1003`) is the path guard. `mix
gatehouse.hooks.check` SHALL run each `PreToolUse` hook whose matcher
matches `Bash` in the project's and the user's Claude settings and in
the enabled plugins, with a fixed corpus of read-only commands that name
each `readonly:` path and each word of a write verb inside a longer
word, each with a 10 s bound, and SHALL fail naming each hook and input
the hook refuses. `docs/agents/conventions.md` SHALL state the
workarounds for a third-party hook the check names.

#### Scenario: the plugin's own hooks pass the corpus {#verification/FR-1052/S1}
- **GIVEN** a fixture project whose only hooks are the plugin's, and a `readonly:` glob `openspec/specs/**`
- **WHEN** `mix gatehouse.hooks.check` runs
- **THEN** it passes and names the corpus inputs it ran

#### Scenario: a hook that reads command text {#verification/FR-1052/S2}
- **GIVEN** the fixture of S1 plus a project hook that refuses any command containing `openspec/specs`
- **WHEN** the check runs
- **THEN** it fails naming that hook and the input `cat openspec/specs/verification/spec.md`
