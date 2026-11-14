## ADDED Requirements

### Requirement: `verification/FR-1223` - the text step refuses configured characters in the scopes a product names

With `text: [forbid: [rule]]` in `.gatehouse.exs`, each `rule` a keyword
list of `name:` (a string), `chars:` (a list of one-character strings),
`scopes:` and optionally `skip:` (globs) and `replace:` (a string), the
`text` step SHALL report, for every file `Gatehouse.Text` already lists
and no `skip:` glob covers, each line in which a listed character occurs
inside a scope. `scopes:` SHALL be a keyword list of globs by kind:
`text:` (every line of the file), `strings:` (only the contents of
string literals and sigil bodies of an Elixir file, never a comment, and
never a `@doc`, `@moduledoc`, `@typedoc` or `@shortdoc` value), and
`strings_with:` (an optional regex that a literal must also match, so a
product refuses a character only in literals of its own language). A
finding SHALL name the rule, file and line. A rule with no `name:`, no
`chars:`, an empty `scopes:` or a `replace:` holding a listed character
SHALL be a finding on `.gatehouse.exs`. `mix gatehouse.fix` SHALL
replace each listed character with `replace:` inside the same scopes of
every rule that has one, and SHALL write no byte outside those scopes.
`forbid: []`, the default, checks nothing, and `cyrillic:` and `allow:`
(`verification/FR-1040`) are unchanged.

#### Scenario: a dash in prose and in a literal {#verification/FR-1223/S1}
- **GIVEN** a rule `chars: ["\u{2014}", "\u{2013}"]` with `text: ["**/*.md"]` and `strings: ["lib/**/*.ex"]`, a Markdown file holding U+2014 on line 4, and an Elixir file holding U+2013 in a string literal on line 7, in a comment on line 9 and in a `@moduledoc` on line 2
- **WHEN** the `text` step runs
- **THEN** it reports the Markdown file line 4 and the Elixir file line 7, and no other line

#### Scenario: skip and strings_with narrow the rule {#verification/FR-1223/S2}
- **GIVEN** the files of S1 plus a test file under a `skip:` glob holding U+2014 in a literal, and `strings_with:` set to a Cyrillic regex over a lib file holding U+2014 in an English literal on line 3
- **WHEN** the `text` step runs
- **THEN** the skipped file and line 3 are not reported

#### Scenario: a malformed rule is a finding {#verification/FR-1223/S3}
- **GIVEN** rules with no `chars:`, with an empty `scopes:`, and with `replace:` equal to a listed character
- **WHEN** the `text` step runs
- **THEN** each rule is reported on `.gatehouse.exs` and no file is scanned for it

#### Scenario: the repair stays inside the scopes {#verification/FR-1223/S4}
- **GIVEN** the files of S1 and `replace: "-"`
- **WHEN** `mix gatehouse.fix` runs
- **THEN** line 4 of the Markdown file and line 7 of the Elixir file hold `-`, every other byte of both files is unchanged, and a second run changes nothing

### Requirement: `verification/FR-1224` - a test file names what it protects

With `source_rules: [test_headers: [tests: [glob], within: N, markers: [string]]]`
the `source_rules` step SHALL report every file matching `tests:` that
has, within its first `within:` lines (default 5), no comment line
starting `# ` and one of `markers:` (default `protects:` and `guards:`)
followed by a non-blank word. The finding SHALL name the file and the
markers. The rule SHALL find nothing when `test_headers:` is absent.

#### Scenario: a test file without a header {#verification/FR-1224/S1}
- **GIVEN** `tests: ["test/**/*_test.exs"]` and two files, one starting `# protects: invoice totals` and one starting `defmodule`
- **WHEN** the `source_rules` step runs
- **THEN** it reports the second file only, naming both markers

#### Scenario: a blank or late header does not count {#verification/FR-1224/S2}
- **GIVEN** a file whose line 1 is `# protects:` with nothing after it, and a file whose `# guards: abc123, a lost row` is on line 6
- **WHEN** the step runs with `within: 5`
- **THEN** both files are reported

#### Scenario: no configuration, no finding {#verification/FR-1224/S3}
- **GIVEN** a project without `test_headers:` holding a test file with no header
- **WHEN** the step runs
- **THEN** the rule reports nothing

### Requirement: `verification/FR-1225` - a source file keeps its comment share under a ceiling

With `source_rules: [comment_ratio: [paths: [glob], max: float]]` the
`source_rules` step SHALL report every file matching `paths:` whose
comment lines, lines whose first non-blank character is `#`, exceed `max:`
as a share of its non-blank lines. The finding SHALL name the file, its
share and `max:`. A file with no non-blank line SHALL be skipped. The rule
SHALL find nothing when `comment_ratio:` is absent.

#### Scenario: a file over the ceiling {#verification/FR-1225/S1}
- **GIVEN** `paths: ["lib/**/*.ex"]`, `max: 0.25`, a file of 10 non-blank lines with 3 comments and a file of 10 with 2
- **WHEN** the step runs
- **THEN** it reports the first file with share 0.3 and `max` 0.25 and not the second

#### Scenario: blank lines do not count {#verification/FR-1225/S2}
- **GIVEN** the second file of S1 with 20 blank lines added
- **WHEN** the step runs
- **THEN** it is still not reported

#### Scenario: no configuration, no finding {#verification/FR-1225/S3}
- **GIVEN** a project without `comment_ratio:` holding a file of only comments
- **WHEN** the step runs
- **THEN** the rule reports nothing
