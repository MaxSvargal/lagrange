## RENAMED Requirements

- FROM: `### Requirement: `deployment/FR-604` - every mirror refuses Cyrillic in the messages of a pushed commit`
- TO: `### Requirement: `deployment/FR-604` - every mirror refuses Cyrillic in the messages of a pushed commit unless the pushed tip's product allows it`

## MODIFIED Requirements

### Requirement: `deployment/FR-604` - every mirror refuses Cyrillic in the messages of a pushed commit unless the pushed tip's product allows it

The `loop_host` role SHALL install a `pre-receive` hook on every repository mirror it declares, whatever the row's settings. The hook SHALL refuse a push whose new commits, those of `rev-list NEW --not --all`, hold Cyrillic in a message, naming the sha and the message line, and SHALL let a push of English messages, a branch with no new commit and a deletion through. Commits the mirror already holds SHALL NOT be judged. A `rev-list` that fails SHALL refuse the push.

The hook SHALL skip the check for an updated ref when the `.gatehouse.exs` at that ref's new tip holds exactly one `text: [...]` list whose first `cyrillic:` setting is `:allow` (`verification/FR-1041`), read with comments removed. The tip alone decides: the commit that adds the setting is not judged by it being absent before, and a push whose tip sets `:forbid` or drops the setting is judged whole. Each ref of a push SHALL be decided by its own tip. A file the match does not read as above, or no file, SHALL keep the check on.

#### Scenario: English on Cyrillic history {#deployment/FR-604/S1}
- **GIVEN** a mirror holding a commit with Cyrillic in its message
- **WHEN** a push adds an English commit
- **THEN** it is accepted

#### Scenario: a Russian quote in a person trailer {#deployment/FR-604/S2}
- **GIVEN** a pushed commit whose line 3 holds Cyrillic
- **WHEN** the mirror receives it
- **THEN** the push is refused naming the sha and line 3, the text is not repeated and the ref does not move

#### Scenario: a merge commit and a fixup {#deployment/FR-604/S3}
- **GIVEN** a push of a merge commit and a `fixup!` commit holding Cyrillic
- **WHEN** the mirror receives it
- **THEN** both are named and no ref of the push moves

#### Scenario: no new commit and a deletion {#deployment/FR-604/S4}
- **GIVEN** a new branch at an existing commit and then its deletion
- **WHEN** each is pushed
- **THEN** both are accepted

#### Scenario: every row gets the hook {#deployment/FR-604/S5}
- **GIVEN** the role's `mirrors.yml`
- **WHEN** its pre-receive task is read
- **THEN** it loops over every `lagrange_loop_repos` row with no `when:`

#### Scenario: the pattern is generated {#deployment/FR-604/S6}
- **GIVEN** the hook script
- **WHEN** its generated block is compared to `Gatehouse.Text.cyrillic_byte_pattern/0`
- **THEN** they are equal

#### Scenario: a tip that allows Cyrillic passes {#deployment/FR-604/S7}
- **GIVEN** a push whose tip `.gatehouse.exs` holds `text: [cyrillic: :allow]`, the first pushed commit adding it, and Cyrillic in the messages of both commits
- **WHEN** the mirror receives it
- **THEN** it is accepted

#### Scenario: a doubtful or opposite setting keeps the check {#deployment/FR-604/S8}
- **GIVEN** a tip with no setting, `:forbid`, `:forbid` before `:allow`, a commented `:allow`, `:allow` in another key, `:allowed`, or two `text:` lists
- **WHEN** a push with a Cyrillic message arrives
- **THEN** it is refused naming the sha

#### Scenario: the tip decides when a push turns the choice off {#deployment/FR-604/S9}
- **GIVEN** a push whose first commit adds `:allow` with Cyrillic in its message and whose tip commit sets `:forbid`
- **WHEN** the mirror receives it
- **THEN** it is refused naming the first commit

#### Scenario: each ref has its own tip {#deployment/FR-604/S10}
- **GIVEN** one push of a branch whose tip allows Cyrillic and a branch whose tip does not, each with a Cyrillic message
- **WHEN** the mirror receives it
- **THEN** the second is named with its ref and the first is not

#### Scenario: a new branch and a deletion on an allowing tip {#deployment/FR-604/S11}
- **GIVEN** a mirror whose main allows Cyrillic
- **WHEN** a new branch at that commit is pushed and then deleted
- **THEN** both are accepted
