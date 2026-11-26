## ADDED Requirements

### Requirement: `coding-loop/FR-472` - person steps run from a runbook and stop at the first failure

`mix gatehouse.person RUNBOOK` SHALL run the steps of the file in order,
each of kind `commit`, `merge`, `push`, `prepush` or `check`, and SHALL
stop at the first step that exits non-zero without running a later one. It
SHALL log each step with its exit code, print one summary line, and exit
non-zero when it stopped. A `commit` step SHALL write its `Approved-By`
trailers in the last paragraph of the message. The command SHALL run under
the actor that started it and SHALL NOT permit a step that actor is
refused elsewhere.

#### Scenario: a refused check stops the push {#coding-loop/FR-472/S1}
- **GIVEN** a runbook of a `check` that exits 2, then a `push`
- **WHEN** the command runs
- **THEN** the push does not run, nothing reaches the remote, the log holds the check with exit 2, and the summary says it stopped at step 1

#### Scenario: every step passes {#coding-loop/FR-472/S2}
- **GIVEN** a runbook of a passing `check`, a `commit`, a `merge` and a `prepush`
- **WHEN** the command runs
- **THEN** each step is logged with exit 0 and the summary line reads `ok 4/4`

#### Scenario: trailers in one paragraph {#coding-loop/FR-472/S3}
- **GIVEN** a `commit` step with a body and an `Approved-By` trailer
- **WHEN** it runs
- **THEN** `git interpret-trailers --parse` on the commit message prints the trailer

### Requirement: `coding-loop/FR-964` - an acceptance builds a review packet and checks the tip and the paths first

`mix gatehouse.person.accept BRANCH --patch DIR --expect-tip SHA` SHALL
refuse to start, exit 2, when `GATEHOUSE_ACTOR` or `GATEHOUSE_LOOP` names
an agent, a runner or a loop. It SHALL read the branch tip on the
branch's remote and stop, naming both, when it is not SHA. It SHALL apply
DIR's patches in name order on a throwaway worktree at SHA, group the
staged paths by change directory, and stop before any commit when a patch
does not apply or a path lies outside its change directory and the
manifest's `Paths:`. It SHALL write `DIR/packet.md` holding, per change
directory, the diff, the files, the manifest's `Rule:` lines and the
output of `openspec validate CHANGE --strict`. Without `--yes` it SHALL
stop after the packet, writing no commit.

#### Scenario: a moved tip stops before anything is applied {#coding-loop/FR-964/S1}
- **GIVEN** a fixture branch on a bare remote at T2 and `--expect-tip T1`
- **WHEN** the task runs
- **THEN** it exits non-zero naming T1 and T2, and no worktree, packet or commit is left

#### Scenario: a path outside the change directory stops it {#coding-loop/FR-964/S2}
- **GIVEN** a patch that touches `openspec/changes/a/tasks.md` and `lib/x.ex`, with no `Paths:` line naming `lib/x.ex`
- **WHEN** the task runs
- **THEN** it exits non-zero naming `lib/x.ex`, and no commit is written

#### Scenario: an agent actor is refused {#coding-loop/FR-964/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** the task runs with `--yes`
- **THEN** it exits 2 naming the actor and reads no patch

#### Scenario: without --yes only the packet is written {#coding-loop/FR-964/S4}
- **GIVEN** a valid patch set for two change directories at the expected tip
- **WHEN** the task runs without `--yes`
- **THEN** `packet.md` holds a section per change directory with its diff, its rules and its validate output, and the remote is unchanged

### Requirement: `coding-loop/FR-965` - an acceptance writes one person commit per change directory and proves the push

With `--yes`, after the checks of `coding-loop/FR-964` pass, the task
SHALL write one commit per change directory holding only that
directory's paths and the manifest paths assigned to it, each message
ending in one trailer paragraph with `Change:`, `Approved-By: person`,
`Approval-Rule:` and `Person:` from the git identity. It SHALL push
`HEAD:refs/heads/BRANCH` to the remote once, with no forced update, and
SHALL then read the remote head with `git ls-remote`; a head that is not
the local head SHALL exit 5 naming both. It SHALL remove its worktree
and print the pushed head.

#### Scenario: two change directories give two commits and a proven push {#coding-loop/FR-965/S1}
- **GIVEN** a valid patch set for change directories `a` and `b` at the expected tip
- **WHEN** the task runs with `--yes`
- **THEN** the remote branch is two commits ahead of the tip, each touches one change directory, `git interpret-trailers --parse` prints the four trailers of each, and the task prints the remote head

#### Scenario: a remote that does not hold the head fails {#coding-loop/FR-965/S2}
- **GIVEN** a remote whose `post-receive` hook moves the branch back to the expected tip
- **WHEN** the task runs with `--yes`
- **THEN** it exits 5 naming the local and the remote head
