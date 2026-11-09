## ADDED Requirements

### Requirement: `verification/FR-1154` - a source rule refuses a hand-rolled replacement of a routed task

`Gatehouse.SourceRules.PlatformBypass` SHALL read the routed tokens of
`platform/FR-222` and SHALL report, as a refusal, each line that holds
a token as a whole word (no letter, digit, `_`, `.` or `-` on either
side) in a shell script (a file ending `.sh` or
`.bash`, or whose first line starts with `#!`) or in an `.ex` or `.exs`
file, outside the directory of the package that declares the token and
outside `deps/`. A line whose first non-blank character is `#` in a
shell script SHALL not count. The finding SHALL name the token, the
row's command and its package, and say that a missing step goes to that
package as a change. A file the rule's row in the `seams:` file of
`source_rules:` permits, with its reason, SHALL pass.

#### Scenario: a bootstrap script that installs packages {#verification/FR-1154/S1}
- **GIVEN** a fixture product with `scripts/bootstrap.sh` holding `sudo pg_createcluster 18 main`, and a resolved `lagrange_host` whose table lists `pg_createcluster` for `mix host.converge`
- **WHEN** the `source_rules` step runs
- **THEN** it fails at `scripts/bootstrap.sh` on that line, naming `mix host.converge` and `lagrange_host`

#### Scenario: the declaring package and a permitted file pass {#verification/FR-1154/S2}
- **GIVEN** the same token in `packages/lagrange_host/priv/ansible/roles/databases/files/upgrade.sh`, in a comment line of another script, and in a script the seams file permits with a reason
- **WHEN** the `source_rules` step runs
- **THEN** none of the three is a finding

#### Scenario: a product module that stands in for a loop seam {#verification/FR-1154/S3}
- **GIVEN** a fixture product with `lib/my_app/loop_gate.ex` defining `Mix.Tasks.Gatehouse.Run`, and a resolved `gatehouse` whose row for `mix gatehouse.run` lists that module name
- **WHEN** the `source_rules` step runs
- **THEN** it fails at that file naming `mix gatehouse.run`, and the same name in `gatehouse`'s own `lib/` is no finding

### Requirement: `verification/FR-1155` - a hook refuses a script that hand-rolls a routed task as it is written

The plugin SHALL register a `PreToolUse` hook on `Write`, `Edit`,
`MultiEdit` and `Bash` that reads `references/bypass.tsv` of the
`lagrange-tasks` skill and starts no Mix. For a `Write`, `Edit` or
`MultiEdit` whose target is a shell script by the test of
`verification/FR-1154` and whose new text holds a token as a whole
word, outside the declaring package's directory, it SHALL deny the call
with a reason naming the token, the command and the package. For a
`Bash` command that holds a token it SHALL allow the call and add one
line of context naming the command, at most once per row per session.
With `LAGRANGE_BYPASS_GUARD=off` in its environment, or with an
unreadable `bypass.tsv`, it SHALL allow every call and add nothing.

#### Scenario: a scratchpad script is refused {#verification/FR-1155/S1}
- **GIVEN** a hook input for `Write` of `/tmp/scratch/pg-upgrade.sh` whose content holds `pg_upgradecluster 16 main`
- **WHEN** the hook runs
- **THEN** it prints a `deny` decision whose reason names `mix host.pg_upgrade` and `lagrange_host`

#### Scenario: a command over ssh gets one line of context {#verification/FR-1155/S2}
- **GIVEN** two hook inputs in one session for `Bash` commands `ssh dev 'sudo apt-get install -y erlang'` and `ssh dev 'sudo apt-get install -y git'`
- **WHEN** the hook runs on each
- **THEN** both are allowed, the first gets one context line naming `mix host.converge` and the second gets none

#### Scenario: the person turns it off {#verification/FR-1155/S3}
- **GIVEN** the input of S1 and `LAGRANGE_BYPASS_GUARD=off` in the hook's environment
- **WHEN** the hook runs
- **THEN** it exits 0 and prints no decision

### Requirement: `verification/FR-1156` - each caught bypass is one event, and the weekly report counts them by stage

The hook of `verification/FR-1155`, the rule of `verification/FR-1154`
and a review finding with rule `platform_bypass` that ends `confirmed`
(`coding-loop/FR-171`) SHALL each append one `platform_bypass` event
holding the stage (`hook`, `rule` or `review`), the declaring package,
the row's command and the decision, and no path, token, command line or
text. The rule SHALL append one event per finding per tree hash, so a
re-run on the same tree appends none. The `lagrange-reviewer` skill
SHALL record a finding that hand-rolls a routed task with rule
`platform_bypass`. `mix gatehouse.metrics` SHALL print, in its review
section, the week's count per stage and per package, and the review
stage's count against its target in the targets file.

#### Scenario: three stages in one week {#verification/FR-1156/S1}
- **GIVEN** fixture events of one week: two `hook` denials, one `rule` finding and one `review` finding confirmed, all for `lagrange_host`
- **WHEN** `mix gatehouse.metrics --week` runs for that week
- **THEN** the review section prints the counts 2, 1 and 1 under `lagrange_host`, and no event holds a path or a token

#### Scenario: a re-run on the same tree counts once {#verification/FR-1156/S2}
- **GIVEN** a fixture tree with one rule finding
- **WHEN** the `source_rules` step runs twice on the same tree hash
- **THEN** one `platform_bypass` event with stage `rule` is appended

### Requirement: `verification/FR-1157` - a diff that changes a rule is judged on the whole tree

When the diff touches a module listed under `source_rules: [modules:]`
or the module named by `source_rules: [hygiene: [rows:]]`, the
`source_rules` step SHALL run whatever other paths the diff touches.
For each rule that module returns and each tree where the rule has hits
on lines the diff does not add, the step SHALL fail, naming the rule,
the tree and each hit, unless the same diff writes that tree's ceiling
row for the rule with the number of hits it holds. Once the row is
written, the hits SHALL count toward it as `testing/FR-053` says, and a
diff that touches neither module SHALL keep that requirement's
added-line rule.

#### Scenario: a new hygiene row with old hits {#verification/FR-1157/S1}
- **GIVEN** a fixture tree with two existing test lines that a new hygiene row matches, and a diff that adds only that row to the rows module
- **WHEN** `precommit` runs
- **THEN** the `source_rules` step runs and fails naming the rule and both lines, and passes when the same diff writes the tree's row for the rule at 2

#### Scenario: an unrelated diff keeps the added-line rule {#verification/FR-1157/S2}
- **GIVEN** the tree of S1 after the rule and its row landed, and a diff that edits one unrelated test
- **WHEN** `precommit` runs
- **THEN** the two old hits count toward the row and do not fail the step

#### Scenario: a rule module change is not skipped {#verification/FR-1157/S3}
- **GIVEN** a fixture project whose `source_rules` step lists paths that do not match its rule module's file, and a diff touching only that file
- **WHEN** `precommit` plans its steps
- **THEN** the `source_rules` step is planned and runs
