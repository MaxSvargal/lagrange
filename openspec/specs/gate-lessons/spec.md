# gate-lessons Specification

## Purpose
The gate failure journal, the friction report and the lessons promoted from them.

## Requirements

### Requirement: `verification/FR-1106` - each refusal outside a gate run is recorded

Each refusal of the `commit-msg` and `pre-commit` hooks, `mix
gatehouse.openspec.approve`, `mix gatehouse.openspec.status`, `mix
gatehouse.openspec.ids` and the gatehouse-openspec plugin's hooks SHALL
append one row to a friction ledger under the checkout's common git
directory, beside the catch ledger, that every worktree shares and
nothing commits. A row SHALL hold the time, the source, the refusal
key, the branch, the head commit and the fix line, and SHALL NOT hold
the refused command, message or file content. A failure to write the
row SHALL NOT change the refusal or its exit status.

#### Scenario: a refused commit is recorded {#verification/FR-1106/S1}
- **GIVEN** a fixture repository with the shipped hooks, on branch `lane`
- **WHEN** a commit is refused by the `commit-msg` hook for an `Approved-By:` line written by hand
- **THEN** the friction ledger gains one row with source `commit-msg`, branch `lane` and the head commit, and the row does not contain the subject

#### Scenario: an approve refusal is recorded {#verification/FR-1106/S2}
- **GIVEN** a fixture tree with an in-progress change
- **WHEN** `mix gatehouse.openspec.approve` refuses it
- **THEN** the friction ledger gains one row with source `approve` and the refusal's key

#### Scenario: an unwritable ledger changes nothing {#verification/FR-1106/S3}
- **GIVEN** the fixture of S1 with the ledger's directory not writable
- **WHEN** the commit of S1 is attempted
- **THEN** it is refused with the same output and exit status as with a writable ledger

### Requirement: `verification/FR-1107` - a report lists the top causes of friction

`mix gatehouse.report --friction` SHALL read the friction ledger and the
`failed` rows of the catch ledger within a window, 7 days unless
`--since DAYS` says otherwise, and print one line per key: its count,
the number of distinct branches, the number of repeats on the same head
and the fix line, ordered by count and then repeats. With `--transcripts
DIR` it SHALL also count the error results in the session files under
DIR that match a row of a fixed pattern table, and print each pattern's
count, zero included. It SHALL change no gate and no ledger.

#### Scenario: causes ranked by count {#verification/FR-1107/S1}
- **GIVEN** a fixture friction ledger with five `commit-msg` rows on two branches, two of them on one head, and three `approve` rows, and a catch ledger with four failed `precommit/format` rows
- **WHEN** `mix gatehouse.report --friction` runs
- **THEN** it prints `commit-msg` first with count 5, 2 branches and 1 repeat, then `precommit/format` with 4, then `approve` with 3

#### Scenario: the window {#verification/FR-1107/S2}
- **GIVEN** the fixture of S1 with two more `approve` rows dated 10 days ago
- **WHEN** it runs without `--since`, then with `--since 14`
- **THEN** `approve` has count 3, then 5

#### Scenario: harness refusals from session files {#verification/FR-1107/S3}
- **GIVEN** a directory of fixture session files holding two refused edits of an unread file and one blocked `sleep`
- **WHEN** it runs with `--transcripts` naming that directory
- **THEN** it prints the edit pattern with 2, the `sleep` pattern with 1, every other pattern with 0, and no text from the session files

### Requirement: `verification/FR-1076` - a repository counts how often sessions read its agent docs

`mix gatehouse.docs_reads [--since <date>]` SHALL count, per file and per
section, the reads that Claude Code sessions of the repository made of
the files `.gatehouse.exs` names under `docs:` and of
`openspec/specs/*/spec.md`, and how many of them read the whole file. A
read SHALL be a `Read` call, or a shell `cat`, `head` or `sed -n` naming
the file. It SHALL read the transcripts under each directory of
`$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`) and of every
`--projects` flag whose name starts with the repository's escaped path,
SHALL print a table, and SHALL write nothing and never fail.

#### Scenario: reads from two config dirs {#verification/FR-1076/S1}
- **GIVEN** a fixture transcript with two `Read` calls of `docs/agents/testing.md` under one projects dir and one `sed -n 1,20p` of it under a second dir passed with `--projects`
- **WHEN** the task runs
- **THEN** it prints three reads of that file, two of them whole

#### Scenario: another repository's sessions {#verification/FR-1076/S2}
- **WHEN** a transcript directory's name starts with another repository's escaped path
- **THEN** its reads are not counted

### Requirement: `verification/FR-1013` — a failed gate step appends a scrubbed row to a local journal

When a repository commits `openspec/lessons.tsv`, each failed gate step SHALL append one row to the checkout's journal in the user cache directory, which its worktrees share and no repository tracks. The row SHALL hold the date, a signature, the source `gate`, the cost in minutes, the requirement `-` and the status `open`. The signature SHALL be the step's name and its first error line, with every environment value six characters or longer, every secret-shaped token, sha, number, temporary path and port replaced by a placeholder. The same step failing again on the same head SHALL NOT append a row. A failed step SHALL change no tracked file. Without `openspec/lessons.tsv`, no row SHALL be written.

#### Scenario: a failed step {#verification/FR-1013/S1}
- **GIVEN** a repository with `openspec/lessons.tsv` and a precommit step that fails
- **WHEN** the gate finishes
- **THEN** one `gate` row is appended to the journal whose signature names the step and its first error line

#### Scenario: an environment value in the output {#verification/FR-1013/S2}
- **GIVEN** a failed step whose first error line holds the value of an environment variable and a key-shaped token
- **WHEN** the row is written
- **THEN** the row holds `$NAME` and `<secret>` and neither value

#### Scenario: two worktrees {#verification/FR-1013/S3}
- **GIVEN** two worktrees of one checkout
- **WHEN** the same step fails in each
- **THEN** both rows land in one journal

#### Scenario: a rerun on the same head {#verification/FR-1013/S4}
- **GIVEN** a journal row for a signature at head `H`
- **WHEN** the same step fails with the same signature again at `H`
- **THEN** no row is appended

#### Scenario: the tree stays clean {#verification/FR-1013/S5}
- **WHEN** a gate step fails in a repository with `openspec/lessons.tsv`
- **THEN** `git status` shows no change

#### Scenario: a repository without a ledger {#verification/FR-1013/S6}
- **GIVEN** a repository with no `openspec/lessons.tsv`
- **WHEN** a gate step fails
- **THEN** no journal row is written and no `openspec/lessons.tsv` is created

### Requirement: `verification/FR-1014` — deploy outcomes reach the journal and corrections reach the ledger

`mix host.deploy` SHALL append one `host` journal row when it ends `degraded`, `failed`, or with a `deployment/FR-223` finding, with the outcome in its signature and the deploy's wall time as its cost. `mix lagrange.lessons add` SHALL append one row to `openspec/lessons.tsv` with the signature, source and cost it is given, scrubbed as `verification/FR-1013` requires.

#### Scenario: a degraded deploy {#verification/FR-1014/S1}
- **GIVEN** a product with `openspec/lessons.tsv`
- **WHEN** `mix host.deploy` ends `degraded`
- **THEN** one `host` journal row is appended naming `degraded`, and `openspec/lessons.tsv` is unchanged

#### Scenario: a good deploy {#verification/FR-1014/S2}
- **WHEN** `mix host.deploy` ends `ok` with no health finding
- **THEN** no row is appended

#### Scenario: a review correction {#verification/FR-1014/S3}
- **WHEN** `mix lagrange.lessons add "claim: overstated" --source review --cost 20` runs
- **THEN** one `review` row with cost 20 and status `open` is appended to `openspec/lessons.tsv`

### Requirement: `verification/FR-1015` — a recurring or costly signature is promoted and prints a capped draft

`mix lagrange.lessons` SHALL promote a journal signature to `openspec/lessons.tsv` when it has 3 or more journal rows or 30 or more minutes in all, appending its rows `open`. A journal signature whose last ledger row reads `guarded` SHALL be promoted on its first row, written `recurred`. The task SHALL print each ledger signature with its count, total cost and status, `recurred` first. For an `open` ledger signature with no requirement id it SHALL print a draft OpenSpec proposal whose Why cites the rows, at most `LAGRANGE_LESSONS_DRAFTS` a week (default 2), and SHALL list further signatures on one line each. The task SHALL write no file in the tree but `openspec/lessons.tsv`, and SHALL commit nothing.

#### Scenario: three occurrences {#verification/FR-1015/S1}
- **GIVEN** three journal rows of one signature the ledger does not hold
- **WHEN** `mix lagrange.lessons` runs
- **THEN** the three rows are appended to `openspec/lessons.tsv` and a draft lists their dates and sources

#### Scenario: below the threshold {#verification/FR-1015/S2}
- **GIVEN** two journal rows of one signature costing 4 minutes in all
- **WHEN** `mix lagrange.lessons` runs
- **THEN** `openspec/lessons.tsv` is unchanged

#### Scenario: a guarded signature fails again {#verification/FR-1015/S3}
- **GIVEN** a ledger whose last row for a signature reads `guarded`, and one new journal row of it
- **WHEN** `mix lagrange.lessons` runs
- **THEN** a `recurred` row is appended and the signature prints first

#### Scenario: the weekly cap {#verification/FR-1015/S4}
- **GIVEN** three `open` ledger signatures with no requirement id and no draft printed this week
- **WHEN** `mix lagrange.lessons` runs
- **THEN** it prints two drafts and names the third on one line, without a draft

#### Scenario: nothing else written {#verification/FR-1015/S5}
- **WHEN** `mix lagrange.lessons` promotes a signature and prints a draft
- **THEN** `git status` shows only `openspec/lessons.tsv` changed, and no commit is made

### Requirement: `verification/FR-1016` — a guarded lesson names a requirement and its check

A change MAY list `lessons:` in its `contract.yaml`, each with a `signature:`, a `requirement:` and a `check:`. `mix openspec.check` SHALL fail an entry whose signature has no row in `openspec/lessons.tsv`, whose requirement is not in the change's spec delta, or whose check is not a gate step the gates list, a test path in the change's contract rows, or a `mix` task the tree defines. A check naming a Markdown file SHALL fail. Archiving the change SHALL append one `guarded` row per entry, naming its requirement id.

#### Scenario: a gate step guard {#verification/FR-1016/S1}
- **GIVEN** a change listing a ledger signature, a requirement in its delta and a `check:` naming a gate step
- **WHEN** `mix openspec.check` runs
- **THEN** it passes

#### Scenario: a prose guard {#verification/FR-1016/S2}
- **GIVEN** a change listing a signature with `check: AGENTS.md`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change and the entry

#### Scenario: a requirement outside the change {#verification/FR-1016/S3}
- **GIVEN** a change listing a signature with a requirement its spec delta does not hold
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the requirement

#### Scenario: archive marks the rows {#verification/FR-1016/S4}
- **GIVEN** a change listing two signatures
- **WHEN** it is archived
- **THEN** two `guarded` rows naming their requirement ids are appended to `openspec/lessons.tsv`

### Requirement: `verification/FR-1017` — a product ledger reports platform lessons

`mix lagrange.lessons` SHALL run on a product's own journal and `openspec/lessons.tsv`. A signature naming a file under `deps/lagrange` SHALL be reported as a platform lesson, and its draft SHALL say the change belongs in Lagrange.

#### Scenario: a failure inside the platform {#verification/FR-1017/S1}
- **GIVEN** a product journal with three rows whose signature names `deps/lagrange/packages/gatehouse/lib/gatehouse/gates.ex`
- **WHEN** `mix lagrange.lessons` runs in the product
- **THEN** the signature is marked `platform` and its draft names Lagrange as the change's home

#### Scenario: a product failure {#verification/FR-1017/S2}
- **GIVEN** a product journal with three rows whose signature names a file under the product's `lib`
- **WHEN** `mix lagrange.lessons` runs
- **THEN** the signature is not marked `platform`

### Requirement: `verification/FR-1018` — a proposal's citations resolve

For each change created on or after this requirement's archive date, `mix openspec.check` SHALL resolve every backticked `path:line` citation in `proposal.md` and `design.md`, where the path holds a `.` before an extension or a `/`, so a citation of an extensionless file is resolved too. A path SHALL resolve as written from the root, or by a basename only one tracked file has. A missing file, an ambiguous basename, or a line past the file's end SHALL fail. A citation written `<repo>@<sha>:<path>:<line>` SHALL NOT be resolved. A Why with no citation, no cross-repository citation and no reference to a `## Evidence` section in the design SHALL fail.

#### Scenario: a line past the end {#verification/FR-1018/S1}
- **GIVEN** a new change citing `catches.ex:900` and `catches.ex` has fewer lines
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the citation and the file's length

#### Scenario: an ambiguous basename {#verification/FR-1018/S2}
- **GIVEN** a new change citing `mix.exs:3`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails and asks for a longer path

#### Scenario: a citation to another repository {#verification/FR-1018/S3}
- **GIVEN** a new change citing `axonn@13b01a9ef:ops/host/deploy.sh:179`
- **WHEN** `mix openspec.check` runs
- **THEN** the citation is not resolved and does not fail

#### Scenario: a Why that cites nothing {#verification/FR-1018/S4}
- **GIVEN** a new change whose Why has no citation and whose design has no Evidence section
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change

#### Scenario: an extensionless path is resolved {#verification/FR-1018/S5}
- **GIVEN** a tracked file `ops/bin/run-gate` of 20 lines and a new change whose Why cites `ops/bin/run-gate:30` and `ops/bin/run-gate:12`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails once, naming `ops/bin/run-gate:30` and the file's 20 lines, and the Why counts as citing a file
