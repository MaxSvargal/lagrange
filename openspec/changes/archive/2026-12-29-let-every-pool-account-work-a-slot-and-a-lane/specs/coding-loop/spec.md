## ADDED Requirements

### Requirement: `coding-loop/FR-10190` - a slot's deps files are the runner's to copy

The slot prepare SHALL replace each file under the slot's `deps/` that another
account owns with this account's copy, its contents, mode and times kept, and
SHALL log each file it could not replace.

#### Scenario: another account's deps file {#coding-loop/FR-10190/S1}
- **GIVEN** a slot whose `deps/` holds a file another account owns, and a `_build` file
- **WHEN** the slot is prepared
- **THEN** the deps file is this account's, with the same contents, mode and times, and the `_build` file is untouched

### Requirement: `coding-loop/FR-10191` - a build root's links resolve before each turn

Before each turn as a pool account, every link of the account's build root
`_build/as-USER` that resolves to nothing SHALL be pointed at what the
worktree's own link names, whether the root was copied by this turn, kept
from an earlier one or made by another tool.

#### Scenario: a kept root's dangling link {#coding-loop/FR-10191/S1}
- **GIVEN** a kept build root whose `priv` link `../../../../deps/app/priv` resolves to nothing
- **WHEN** a turn starts
- **THEN** the link reaches the worktree's `deps/app/priv`

### Requirement: `coding-loop/FR-10192` - a pool account's command shares what it writes

`lagrange-as` SHALL run every command with umask 002 and with git trusting
every repository, on both of its branches.

#### Scenario: umask and trust {#coding-loop/FR-10192/S1}
- **GIVEN** a caller with umask 022
- **WHEN** it runs a command through `lagrange-as`, with or without `-n`
- **THEN** the command sees umask 002 and `safe.directory` `*`

### Requirement: `coding-loop/FR-10193` - approve in a watch's root uses its own checkout

`approve` run in a watch's repository root whose base names a remote SHALL
fetch that remote, make the approval commit in a detached checkout of the
fetched base, push it as `coding-loop/FR-730` does, and remove the checkout,
leaving the root's `HEAD` and work tree as they were. With no such remote it
SHALL refuse as `coding-loop/FR-2768` does.

#### Scenario: approved from the watch's root {#coding-loop/FR-10193/S1}
- **GIVEN** a watch's root whose base is `origin/main`, and a draft awaiting approval
- **WHEN** the person runs `approve` there
- **THEN** `approve/<sha8>` on origin carries the approval, the root is unchanged and clean, no extra worktree is left, and the decision is recorded

### Requirement: `coding-loop/FR-10194` - status names a profile's slots that differ from its row

The loop_host role SHALL record the owner row's `slots` in the host profile
as `# inventory slots: N`. `status` SHALL print the profile's `slots` beside
that value when they differ.

#### Scenario: a drifted profile {#coding-loop/FR-10194/S1}
- **GIVEN** a host profile with `slots: 8` and `# inventory slots: 12`
- **WHEN** status is read
- **THEN** it names 8 in the profile and 12 in its inventory row
