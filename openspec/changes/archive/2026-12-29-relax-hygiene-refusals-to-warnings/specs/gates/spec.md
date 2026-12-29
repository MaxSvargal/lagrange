## ADDED Requirements

### Requirement: `gates/FR-1994` - commit-message style warns

The `commit-msg` hook gatehouse ships SHALL print each style finding of a
message, a subject over 72 characters, ending in a period, starting
lowercase, opening in the past tense or a placeholder, a second line that is
not blank and a body line past 72 columns, as a line `commit-msg  warning:`
followed by its fix line, and SHALL NOT refuse the commit for it nor append
a friction row. It SHALL still refuse an empty subject, the `text:
[cyrillic:]` rule as `.gatehouse.exs` sets it, and an `Approved-By:` line
written without `GATEHOUSE_PERSON_TASK`.

#### Scenario: each style finding is committed with a warning {#gates/FR-1994/S1}
- **GIVEN** a fixture repository with the shipped hooks
- **WHEN** it commits, one at a time, an 80-character one-token subject, "Fix the parser..", "Added a thing", "WIP on the parser" and a message whose second line is not blank
- **THEN** each commit is made and its output holds `commit-msg  warning:` and the fix line of its key

#### Scenario: a hand-written approval is still refused {#gates/FR-1994/S2}
- **GIVEN** the fixture of S1
- **WHEN** it commits "Fix the parser" with an `Approved-By: person` line and no `GATEHOUSE_PERSON_TASK`
- **THEN** no commit is made and the output ends with the fix line of `commit_msg.approved_by_by_hand`

### Requirement: `gates/FR-1995` - a partly staged file is formatted in the index

When a staged formatter input has unstaged edits and its staged copy is not
formatted, the `pre-commit` hook SHALL format the staged copy alone, write
the result to the index and go on with the commit, naming the file; the
working copy SHALL keep its unstaged edits byte for byte. When the
formatter cannot format the staged copy, the hook SHALL commit it as staged
and print a warning naming it.

#### Scenario: the staged copy is formatted, the edit kept {#gates/FR-1995/S1}
- **GIVEN** a fixture project with the shipped hooks and an unformatted `lib/b.ex` staged, with a further edit left unstaged
- **WHEN** it commits
- **THEN** the commit is made, the committed `lib/b.ex` is the staged copy formatted, and the working copy still holds the unstaged edit

### Requirement: `gates/FR-1996` - a person's task commits as the person

When `GATEHOUSE_PERSON_TASK` is set on a commit an agent or the runner makes
on a lane, the `pre-commit` hook SHALL run the `readonly` and
`test_integrity` guards with `GATEHOUSE_ACTOR=orchestrator`, so their
findings are reported and refuse nothing.

#### Scenario: an approval in an agent session {#gates/FR-1996/S1}
- **GIVEN** a fixture lane checkout whose `mix` records the `GATEHOUSE_ACTOR` its step saw
- **WHEN** a commit runs with `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_PERSON_TASK=1`
- **THEN** the guard step saw `GATEHOUSE_ACTOR=orchestrator`

### Requirement: `gates/FR-1997` - a held build lock is waited on with a status line

When a step of the `pre-commit` hook has printed Mix's build lock line and
nothing after it for `GATEHOUSE_LOCK_WAIT_S` seconds, the hook SHALL print a
status line naming the holder's pid and the seconds waited so far and keep
waiting. Only after six such bounds SHALL it end the step and refuse the
commit as `testing/FR-2142` describes, the refusal naming the whole wait.
The hook SHALL never signal the holder.

#### Scenario: a leftover holder is waited on, then named {#gates/FR-1997/S1}
- **GIVEN** a lane checkout whose guard step waits on the build lock a leftover process holds, and `GATEHOUSE_LOCK_WAIT_S=1`
- **WHEN** an agent commits
- **THEN** the output holds `waiting 1 s so far on the build lock held by process` with the holder's pid, the refusal says it waited 6 s, and the holder is still alive

### Requirement: `gates/FR-1998` - a branch push prints its openspec findings and goes on

For a push to a branch that is neither the trunk nor under `draft/`, the
`pre-push` hook SHALL run `mix openspec.check` on the pushed trees with no
green verdict as before, print its output, and exit 0 whatever it exits,
naming its exit in one line. A push of a `draft/` head SHALL still exit with
the check's status (`verification/FR-1429`); a push to the trunk is
unchanged.

#### Scenario: a red check on a lane push {#gates/FR-1998/S1}
- **GIVEN** a fixture whose `mix openspec.check` prints a finding under a `failed:` header and exits 1
- **WHEN** a lane branch is pushed
- **THEN** the hook exits 0 and its output holds the finding and the exit

#### Scenario: a red check on a draft push {#gates/FR-1998/S2}
- **GIVEN** the fixture of S1
- **WHEN** a `draft/` branch is pushed
- **THEN** the hook exits 1

## MODIFIED Requirements

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout made with no `GATEHOUSE_ACTOR` SHALL be
made without waiting for the gate. The gate SHALL run on the new commit
in the background and record a verdict keyed by the commit's tree hash,
in the one record the hand-back and the land step also read. A commit
made with `GATEHOUSE_ACTOR` set is judged inside the commit
(`testing/FR-1344`); its tree then holds a verdict and the background
gate SHALL start nothing for it. A further commit on top of a commit
whose verdict is red SHALL go on with a warning naming the red commit, its
failed steps and the first finding of each. The `readonly`,
`test_integrity` and contract guards SHALL still run before a commit with
no actor, with `GATEHOUSE_ACTOR=agent`, or `GATEHOUSE_ACTOR=orchestrator`
in a session with `LAGRANGE_ORCHESTRATOR=1`; for a commit with an actor they run as steps of
the gate inside the commit. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step sleeps 30 s
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** the commit exists within 5 s, and within 60 s a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the commit is made, and the hook's warning names the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it

