## ADDED Requirements

### Requirement: `verification/FR-1208` - an overlong subject is folded into the body

When a commit subject is longer than 72 characters and holds a space at or
before column 68, the message repair SHALL cut the subject at the last such
space, end it with " ...", and insert a first body line of "..." followed by
the rest of the subject, then a blank line, above the body as typed. Words
SHALL not change. A subject with no such space, and a merge, revert or
autosquash subject, SHALL be left as typed.

#### Scenario: an 85-character subject {#verification/FR-1208/S1}
- **GIVEN** a message whose subject is 85 characters of words and whose body has one paragraph
- **WHEN** the repair runs
- **THEN** the subject is at most 72 characters ending " ...", the first body line starts with "..." and holds the rest, a blank line follows, then the paragraph as typed, and the commit-msg check passes

#### Scenario: one long token {#verification/FR-1208/S2}
- **GIVEN** a subject that is one 90-character token
- **WHEN** the repair runs
- **THEN** the message is unchanged and the check refuses it as today

#### Scenario: a merge subject {#verification/FR-1208/S3}
- **GIVEN** a subject `Merge branch '...'` of 80 characters
- **WHEN** the repair runs
- **THEN** it is unchanged

### Requirement: `verification/FR-1209` - the protected-path guard parses commands without failing

The plugin's protected-path guard SHALL split a Bash command into shell
words by shell quoting rules, without compiling any part of the command into
a pattern, and SHALL find each write target of a redirection or of a
writing command. It SHALL deny a target that resolves under one of the
repository's `readonly:` paths and allow every other resolved target. A
target holding a variable or command substitution SHALL be denied only when
its literal text names a read-only path. Text it cannot split SHALL be
judged by the same literal rule, and the guard SHALL never exit with an
error of its own.

#### Scenario: a bracket in a pattern {#verification/FR-1209/S1}
- **GIVEN** the command `grep -n "a\[0\]" lib/x.ex > /tmp/out.txt`
- **WHEN** the guard judges it
- **THEN** it allows it and exits 0

#### Scenario: a variable target outside {#verification/FR-1209/S2}
- **GIVEN** `S=/tmp/scratch; cmd > $S/out.json` and a read-only list of `openspec/specs/`
- **WHEN** the guard judges it
- **THEN** it allows it

#### Scenario: a read-only target {#verification/FR-1209/S3}
- **GIVEN** `echo x >> openspec/specs/testing/spec.md`, and `sed -i '' s/a/b/ openspec/specs/testing/spec.md`
- **WHEN** the guard judges each
- **THEN** it denies both, naming the path

#### Scenario: an unbalanced quote {#verification/FR-1209/S4}
- **GIVEN** a command with an unbalanced quote whose text names `openspec/specs/x.md`, and another whose text names no read-only path
- **WHEN** the guard judges each
- **THEN** it denies the first and allows the second, and neither run crashes
