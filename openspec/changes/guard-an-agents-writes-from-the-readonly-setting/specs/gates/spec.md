## MODIFIED Requirements

### Requirement: `testing/FR-1035` - a checkout runs its own agent hooks

A Lagrange checkout SHALL carry agent settings that enable its own
plugin hooks. An agent's write to a change's `contract.yaml` SHALL be
refused by the plugin's write guard (`verification/FR-1311`) under the
checkout's `readonly:` setting, with a message naming the SCR template,
and the checkout's own settings SHALL register no other hook for it. A
session started in a checkout that differs from the session's project
directory SHALL be told so at start, with the checkout's path.

#### Scenario: a contract write {#testing/FR-1035/S1}
- **GIVEN** a Lagrange checkout with its settings, a `readonly:` setting that holds `openspec/changes/*/contract.yaml`, and an agent session
- **WHEN** the agent writes `openspec/changes/x/contract.yaml`
- **THEN** the write guard refuses the write, and the message names `openspec/templates/scr.md`

#### Scenario: another repository's session {#testing/FR-1035/S2}
- **GIVEN** a session whose project directory is another repository and whose working directory is a Lagrange worktree
- **WHEN** the session starts
- **THEN** the start context names both paths and says Lagrange's hooks are not active
