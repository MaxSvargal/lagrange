## ADDED Requirements

### Requirement: `gates/FR-065` - a commit that changes a protected path carries the person's approval

The protected paths SHALL be the globs of `protected: [paths:]` in `.gatehouse.exs` plus, always, `.gatehouse.exs`, the file the tool hook reads its read-only list from, the directory `core.hooksPath` names and `.claude/hooks/**`. For every actor, the commit-msg hook SHALL refuse a commit that stages a protected path and whose message has no `Approved-By: person` trailer, naming the paths, and the pre-push hook SHALL refuse a push whose new commits include a commit that changes a protected path without that trailer, naming the commit and the paths. When signed person commits are verified (`verification/FR-1314`), the trailer SHALL count only on a commit whose signature is verified.

#### Scenario: an agent commit to the hooks refuses {#gates/FR-065/S1}
- **GIVEN** a staged edit to `.githooks/pre-push` and a message with no trailer, actor agent
- **WHEN** the commit runs
- **THEN** it is refused naming `.githooks/pre-push` and `Approved-By: person`

#### Scenario: a person commit without the trailer refuses too {#gates/FR-065/S2}
- **GIVEN** a staged edit to `.gatehouse.exs`, no trailer, and no actor set
- **WHEN** the commit runs
- **THEN** it is refused naming `.gatehouse.exs`

#### Scenario: the trailer lets it through {#gates/FR-065/S3}
- **GIVEN** the edit of S2 and a message ending in `Approved-By: person`
- **WHEN** the commit runs
- **THEN** it is accepted

#### Scenario: a commit made without hooks is caught at push {#gates/FR-065/S4}
- **GIVEN** a branch with a commit made with hooks disabled that changes `config/readonly_paths.txt` without the trailer
- **WHEN** the branch is pushed
- **THEN** the push is refused naming that commit and the path

#### Scenario: the floor cannot be configured away {#gates/FR-065/S5}
- **GIVEN** `protected: [paths: []]`
- **WHEN** a commit stages `.claude/hooks/guard.sh` without the trailer
- **THEN** it is refused
