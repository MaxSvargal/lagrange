## ADDED Requirements

### Requirement: `deployment/FR-604` - every mirror refuses Cyrillic in the messages of a pushed commit

The `loop_host` role SHALL install a `pre-receive` hook on every repository mirror it declares, whatever the row's settings and whatever the product's text settings. The hook SHALL refuse a push whose new commits, those of `rev-list NEW --not --all`, hold Cyrillic in a message, naming the sha and the message line, and SHALL let a push of English messages, a branch with no new commit and a deletion through. Commits the mirror already holds SHALL NOT be judged. A `rev-list` that fails SHALL refuse the push.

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
