## ADDED Requirements

### Requirement: `coding-loop/FR-518` - a granted lane push is made by the lane

The lane protocol skill SHALL say that a prompt granting the lane a push
is the person's act, and SHALL direct a granted lane to push once, after
its last commit and a green `mix precommit` on that HEAD, with `mix
gatehouse.lane.push` where the product has it, else only with `git -C
<worktree> push server HEAD:refs/heads/lane/<name>` from a `lane/*` branch
and a clean tree. Every other push, a push to any other remote, a force
and a remote branch delete SHALL stay forbidden, with or without a grant.
The orchestrator's lane reference SHALL direct a brief for a lane in
another repository to name that repository's installed lane protocol.

#### Scenario: the protocol names the grant {#coding-loop/FR-518/S1}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md`
- **WHEN** a test reads it
- **THEN** it names a granted push as the person's act, `mix gatehouse.lane.push`, the form `push server HEAD:refs/heads/lane/`, a green `mix precommit` before it, and forbids `origin`, a force and a remote delete, and stays under 200 lines

#### Scenario: the orchestrator names the lane's protocol {#coding-loop/FR-518/S2}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** a test reads it
- **THEN** it directs a brief for a lane in another repository to name that repository's installed `lagrange-lane-protocol`

### Requirement: `coding-loop/FR-519` - an upgrade reinstalls the recorded skills

`mix lagrange.upgrade` SHALL, after the pin moves, reinstall the skills
recorded in `.gatehouse/skills.json` and `.gatehouse/skills.local.json`
from the new pin with the agents and role each records, and SHALL list
in its report each file it replaced and each edited file it left. With
no record it SHALL skip the step.

#### Scenario: a stale copy is replaced {#coding-loop/FR-519/S1}
- **GIVEN** a fixture product whose recorded `lagrange-lane-protocol/SKILL.md` matches its record and differs from the new pin's
- **WHEN** `mix lagrange.upgrade` moves the pin
- **THEN** the file holds the new pin's text, the record its new digest, and the report names the file

#### Scenario: an edited copy is kept {#coding-loop/FR-519/S2}
- **GIVEN** the product of S1 with the installed file edited after install
- **WHEN** `mix lagrange.upgrade` moves the pin
- **THEN** the file is unchanged and the report names it as edited
