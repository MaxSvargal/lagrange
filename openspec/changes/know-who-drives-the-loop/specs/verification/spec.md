## ADDED Requirements

### Requirement: `verification/FR-1312` - the harness and the runner bind the actor

`Gatehouse.Actor` SHALL know four actors, `agent`, `orchestrator`, `runner` and `person`, and every diff check, guard and settings reader SHALL treat `orchestrator` as an agent. The plugin's `SessionStart` SHALL write `GATEHOUSE_ACTOR` to the session's environment file for every Claude session, `orchestrator` for a main session and `agent` for any other, keeping an `agent` or `runner` value the harness already set. A command with `GATEHOUSE_ACTOR` unset SHALL be an agent when it runs inside an agent harness (`CLAUDECODE` or `GATEHOUSE_LOOP` set) and a person only outside one, and any other value than the four SHALL be an agent. The loop SHALL run each coder turn as `agent` and its own commits as `runner`, and SHALL pass no caller's actor on.

#### Scenario: a main session is bound at start {#verification/FR-1312/S1}
- **GIVEN** a checkout with the plugin enabled and a session environment file
- **WHEN** `SessionStart` runs for a main session, and then the session commits an edit of a path `readonly:` protects
- **THEN** the file holds `export GATEHOUSE_ACTOR=orchestrator`, and the `readonly` step blocks the commit

#### Scenario: a harness value is kept {#verification/FR-1312/S2}
- **GIVEN** a coder turn the loop started with `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP=1`
- **WHEN** `SessionStart` runs in it
- **THEN** the environment file holds `export GATEHOUSE_ACTOR=agent`

#### Scenario: unset inside a harness {#verification/FR-1312/S3}
- **GIVEN** a process with `CLAUDECODE=1` and no `GATEHOUSE_ACTOR`
- **WHEN** the `readonly` step runs over an edit of a protected path
- **THEN** the step blocks it as an agent's

#### Scenario: an unknown value {#verification/FR-1312/S4}
- **GIVEN** `GATEHOUSE_ACTOR=human` in a process outside any harness
- **WHEN** `Gatehouse.Actor.current/0` runs
- **THEN** it returns `:agent`

#### Scenario: the person seat {#verification/FR-1312/S5}
- **GIVEN** a terminal with no `CLAUDECODE`, no `GATEHOUSE_LOOP` and no `GATEHOUSE_ACTOR`
- **WHEN** the person commits an edit of a protected path
- **THEN** the `readonly` step reports the path and passes

### Requirement: `verification/FR-1313` - a marked variable is refused for an agent and printed in the brief

Every read of a variable the settings table marks as one an agent may not set SHALL go through `Gatehouse.Config.env/1`, which SHALL stop the command with exit 1 when the variable is set and the actor (`verification/FR-1312`) is `agent`, `orchestrator` or `runner`, naming the variable, the actor and the setting that replaces it. A gate run's `--base` flag SHALL be refused for those actors in the same way unless it names the ref the `base:` setting resolves to. A person actor SHALL keep every marked variable. `mix gatehouse.brief` SHALL print the bound actor, what bound it (`SessionStart`, the harness, the runner or the person seat) and each marked variable with the setting that replaces it.

#### Scenario: an agent moves the base {#verification/FR-1313/S1}
- **GIVEN** an agent actor and `GATEHOUSE_BASE=HEAD` in its environment
- **WHEN** it runs `mix gatehouse.run precommit`
- **THEN** the run exits 1 naming `GATEHOUSE_BASE`, `agent` and the `base:` setting, and no step runs

#### Scenario: the runner and the mirror {#verification/FR-1313/S2}
- **GIVEN** a runner actor and `GATEHOUSE_MIRROR_AHEAD_OK=1`
- **WHEN** a gate reads whether the base may be ahead of its mirror
- **THEN** the command exits 1 naming `GATEHOUSE_MIRROR_AHEAD_OK` and `runner`

#### Scenario: a person keeps the override {#verification/FR-1313/S3}
- **GIVEN** a person actor, a lane two commits ahead of `main`, and `GATEHOUSE_BASE=HEAD~1`
- **WHEN** the person runs `mix gatehouse.run precommit`
- **THEN** the diff steps judge the last commit only

#### Scenario: the brief shows the binding {#verification/FR-1313/S4}
- **GIVEN** a main session bound by `SessionStart`
- **WHEN** it runs `mix gatehouse.brief`
- **THEN** the output names the actor `orchestrator` bound by `SessionStart` and lists `GATEHOUSE_BASE`, `GATEHOUSE_MIRROR_AHEAD_OK` and `LAGRANGE_PERSON` with their settings

#### Scenario: a base flag {#verification/FR-1313/S5}
- **GIVEN** an agent actor and a `base:` setting that resolves to `main`
- **WHEN** it runs `mix gatehouse.run precommit --base HEAD`, then `mix gatehouse.run precommit --base main`
- **THEN** the first exits 1 naming `--base` and the second runs

### Requirement: `verification/FR-1314` - an approval is trusted by its shape and its actor, and a person commit by its signature

`mix gatehouse.openspec.approve` SHALL refuse `--by person` unless the actor (`verification/FR-1312`) is `person`, SHALL refuse every approval for `agent`, and SHALL accept `--by orchestrator` only for a change the approval rules let an orchestrator approve. A person commit SHALL be a commit whose signature git verifies against the allowed signers file the `person_signers:` setting names, with the signer's principal as its person, and its trailers alone SHALL prove nothing. The `readonly` step and the authorship predicate (`verification/FR-1310`) SHALL pass an approval commit (`verification/FR-1232`) carrying `Approved-By: person` only when it is also a person commit, and one carrying `Approved-By: orchestrator` only when the approval rules let an orchestrator approve each change it approves. The allowed signers file SHALL be protected by the write guard whatever the `readonly:` globs name, as the file holding `readonly:` is (`verification/FR-1226`).

#### Scenario: the orchestrator asks to approve as a person {#verification/FR-1314/S1}
- **GIVEN** a main session bound as `orchestrator`
- **WHEN** it runs `mix gatehouse.openspec.approve c --by person`
- **THEN** it is refused naming the person seat, and no commit is made

#### Scenario: trailers without a signature {#verification/FR-1314/S2}
- **GIVEN** an unsigned commit with `Approved-By: person`, `Approval-Rule: by-name` and `Person: alice` that changes `openspec/changes/c/contract.yaml`, which `readonly:` protects
- **WHEN** an agent's `readonly` step runs over the lane
- **THEN** the step blocks the path, naming the commit as unsigned

#### Scenario: a signed approval {#verification/FR-1314/S3}
- **GIVEN** the approval of S2 signed by a key the allowed signers file lists for `alice`
- **WHEN** an agent's `readonly` step runs over the lane
- **THEN** the step passes the path and names `alice` from the signature

#### Scenario: a key the file does not list {#verification/FR-1314/S4}
- **GIVEN** the approval of S2 signed by a key the allowed signers file does not list
- **WHEN** an agent's `readonly` step runs over the lane
- **THEN** the step blocks the path, naming the commit's signer as not allowed

#### Scenario: an orchestrator approval of a change it may not approve {#verification/FR-1314/S5}
- **GIVEN** an approval-shaped commit carrying `Approved-By: orchestrator` for a change whose `blast_radius` is `critical`
- **WHEN** an agent's `readonly` step runs over the lane
- **THEN** the step blocks the change's paths, naming the approval rule that leaves the change to the person

#### Scenario: the signers file is guarded {#verification/FR-1314/S6}
- **GIVEN** a `person_signers:` setting naming `.gatehouse/allowed_signers`, and a `readonly:` setting that does not name it
- **WHEN** an agent writes `.gatehouse/allowed_signers`
- **THEN** the write guard refuses it

## MODIFIED Requirements

### Requirement: `verification/FR-1302` - a person's test rewrite is the baseline for its file

For each test file the `Gatehouse.SourceRules.TestIntegrity` rule
judges, it SHALL find the last commit between the base and HEAD that
touched the file and is a person commit (`verification/FR-1314`) with
one parent. When there is one, the rule SHALL count the file's
removed and added assertion lines, and judge whether the file changed
with no implementation file, over the range from that commit to the
work tree instead of from the base (`verification/FR-1002`), so a later
agent commit does not move the baseline back. With no such commit the
base stays the baseline. Each file SHALL be measured on its own. The
step SHALL name each file it measured from a person commit, with the
commit and the signer's principal.

#### Scenario: a person's rewrite does not block a later agent commit {#verification/FR-1302/S1}
- **GIVEN** a lane with a person commit that removes 42 assertion lines from a test file and adds 10, and no later change to that file
- **WHEN** an agent commits another file and the step runs
- **THEN** the step finds nothing for that file and names the person commit it measured from

#### Scenario: an agent edit after the person commit is still measured {#verification/FR-1302/S2}
- **GIVEN** the lane of S1 and an agent diff that removes three more assertion lines from that file and adds one
- **WHEN** the step runs
- **THEN** the step blocks naming the file and the counts 3 and 1, measured from the person commit

#### Scenario: trailers alone must be complete {#verification/FR-1302/S3}
- **GIVEN** the lane of S1 with the person commit unsigned but carrying `Approved-By: person`, `Approval-Rule: by-name` and `Person: alice`, or signed by a key the allowed signers file does not list
- **WHEN** an agent commits another file and the step runs
- **THEN** the step blocks that file as `verification/FR-1002/S1` says, measured from the base

#### Scenario: files are measured one by one {#verification/FR-1302/S4}
- **GIVEN** a person commit that rewrites test file A, then an agent commit that removes assertion lines from test file B, which no person commit touched
- **WHEN** the step runs
- **THEN** file A is measured from the person commit and file B from the base, so the step blocks B and not A

#### Scenario: an agent commit after the person commit keeps the person baseline {#verification/FR-1302/S5}
- **GIVEN** the lane of S1 and a later agent commit that edits the same file, adding as many assertion lines as it removes
- **WHEN** an agent commits again and the step runs
- **THEN** the step finds nothing for that file and still names the person commit
