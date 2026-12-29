## ADDED Requirements

### Requirement: `verification/FR-1424` - the messages of a commit range are judged for Cyrillic

The platform SHALL judge the message of every commit of a git range, merges and fixups included, and SHALL refuse the range when a message holds Cyrillic, whatever the checkout's `text:` settings. A finding SHALL name the commit sha and the message line and SHALL NOT quote the text. A range git cannot list SHALL be an error, never a pass.

#### Scenario: English messages pass and old history is not judged {#verification/FR-1424/S1}
- **GIVEN** a base commit whose message holds Cyrillic and a new English commit
- **WHEN** the range from the base is judged
- **THEN** it passes

#### Scenario: a Russian quote in a person trailer {#verification/FR-1424/S2}
- **GIVEN** a new commit whose line 4 is a `Person:` trailer holding Cyrillic
- **WHEN** the range is judged
- **THEN** the finding names the sha and line 4 and does not repeat the text

#### Scenario: a merge commit and a fixup {#verification/FR-1424/S3}
- **GIVEN** a merge commit and a `fixup!` commit whose messages hold Cyrillic, and a clean commit between
- **WHEN** the range is judged
- **THEN** exactly the merge and the fixup are named

#### Scenario: an unreadable range fails closed {#verification/FR-1424/S4}
- **GIVEN** a range naming a ref that does not exist
- **WHEN** it is judged
- **THEN** the result is an error naming that git could not read it

#### Scenario: one message text {#verification/FR-1424/S5}
- **GIVEN** a message string whose line 3 holds Cyrillic
- **WHEN** it is judged
- **THEN** line 3 is named, and an English string passes

### Requirement: `verification/FR-1425` - `mix gatehouse.githooks --only commit-msg` installs the message hook alone

`mix gatehouse.githooks --only commit-msg` SHALL set `core.hooksPath` to a gatehouse directory that holds the `commit-msg` hook and no `pre-commit` or `pre-push`, so a clone that commits for a person gets the language check without a local prepush pass. Any other `--only` value SHALL be refused and install nothing. A later plain run SHALL replace the path with the full hooks.

#### Scenario: the hook directory holds the message hook alone {#verification/FR-1425/S1}
- **GIVEN** a checkout with no hooks path
- **WHEN** the task runs with `--only commit-msg`
- **THEN** the hooks path names a directory with `commit-msg` and without `pre-push` and `pre-commit`

#### Scenario: a Cyrillic person trailer is refused at commit {#verification/FR-1425/S2}
- **GIVEN** that checkout with `text: [cyrillic: :forbid]`
- **WHEN** a commit holds Cyrillic on line 3
- **THEN** git refuses it naming line 3, and an English commit succeeds

#### Scenario: an unknown value {#verification/FR-1425/S3}
- **GIVEN** a checkout with no hooks path
- **WHEN** the task runs with `--only pre-push`
- **THEN** it raises a usage error and the hooks path is unset

#### Scenario: a full install replaces it {#verification/FR-1425/S4}
- **GIVEN** a checkout installed with `--only commit-msg`
- **WHEN** the task runs with no option
- **THEN** the hooks path names the full hooks directory

### Requirement: `verification/FR-1426` - every landing path judges its commit messages before it lands

The loop's landing, the land queue's landing and the person commit helper SHALL judge the messages they carry or write and SHALL fail closed, naming the sha and the message line. The loop landing SHALL judge the merge subject and body and the commits of `base..HEAD` after its rebase, before its gate, and report them as gate findings. The queue landing SHALL fail at step `messages` before its finish gate runs. `approve --commit` SHALL refuse Cyrillic in the person or a trailer before it writes a file.

#### Scenario: English messages land {#verification/FR-1426/S1}
- **GIVEN** a loop branch with English messages over a base holding Cyrillic history
- **WHEN** it is landed
- **THEN** it lands

#### Scenario: a Russian quote in a person trailer stops the loop landing {#verification/FR-1426/S2}
- **GIVEN** a branch commit whose line 3 holds Cyrillic
- **WHEN** it is landed
- **THEN** the result is a gate finding at step `messages` naming the sha and line 3, and the base is unchanged

#### Scenario: a fixup and a merge inside the branch {#verification/FR-1426/S3}
- **GIVEN** a branch with a merge commit and a `fixup!` commit holding Cyrillic
- **WHEN** it is landed
- **THEN** both shas are named and the earlier clean commit is not

#### Scenario: a Russian merge subject {#verification/FR-1426/S4}
- **GIVEN** a landing whose subject holds Cyrillic
- **WHEN** it is landed
- **THEN** it fails at step `messages` before anything is merged

#### Scenario: the queue refuses a lane {#verification/FR-1426/S5}
- **GIVEN** a queued lane whose last commit is a `fixup!` holding Cyrillic
- **WHEN** the queue runs
- **THEN** the entry fails at step `messages` naming the sha, and no finish gate step ran

#### Scenario: the queue lands an English lane {#verification/FR-1426/S6}
- **GIVEN** a queued lane with English messages over Cyrillic history
- **WHEN** the queue runs
- **THEN** it lands

#### Scenario: a Cyrillic person {#verification/FR-1426/S7}
- **GIVEN** `approve` with `commit: true` and a person holding Cyrillic
- **WHEN** it runs
- **THEN** it returns an error naming `Person`, writes no file and commits nothing

#### Scenario: a Cyrillic trailer {#verification/FR-1426/S8}
- **GIVEN** `approve` with an extra trailer holding Cyrillic, then one in English
- **WHEN** each runs
- **THEN** the first is refused naming the trailer key and the second commits
