## ADDED Requirements

### Requirement: `sandbox/FR-1587` — a scheduled sweep drops the rebuildable builds of idle slots and idle workspaces

A scheduled sweep SHALL remove the `_build` directory of the non-serving slot of a workspace once its serving file is older than `non_serving_build_days` (default 7), and SHALL remove the root `_build` of a workspace whose record's `last_request_at` and `state_changed_at` are both older than `idle_build_days` (default 14). It SHALL keep every `_release`, so a rollback to the other slot stays instant. A record with no clock SHALL NOT be judged idle.

#### Scenario: a spare slot's build goes after the retention {#sandbox/FR-1587/S1}
- **GIVEN** a workspace serving slot `a`, whose serving file is 8 days old, and a slot `b` holding `_build` and `_release`
- **WHEN** the sweep runs
- **THEN** slot `b` holds `_release` and no `_build`, and slot `a` is untouched

#### Scenario: a recent switch keeps the spare slot whole {#sandbox/FR-1587/S2}
- **GIVEN** the same workspace with a serving file 2 days old
- **WHEN** the sweep runs
- **THEN** slot `b` keeps its `_build` and its `_release`

#### Scenario: an idle workspace loses its root build {#sandbox/FR-1587/S3}
- **GIVEN** a workspace whose record was last requested 20 days ago and changed state 20 days ago
- **WHEN** the sweep runs
- **THEN** its root `_build` is gone and its `.git`, sources and `deps` remain

#### Scenario: a record without a clock is kept {#sandbox/FR-1587/S4}
- **GIVEN** a workspace whose record has no `last_request_at` and no `state_changed_at`
- **WHEN** the sweep runs
- **THEN** nothing in that workspace is removed

### Requirement: `sandbox/FR-1588` — the workspace of a deleted project goes after a grace period

The sweep SHALL remove the whole workspace directory of a project whose `deleted_at` is older than `deleted_grace_days` (default 14), when no publish of it is running and its record neither serves nor starts. A project deleted more recently SHALL keep its workspace.

#### Scenario: a long-deleted project's workspace is removed {#sandbox/FR-1588/S1}
- **GIVEN** a project deleted 20 days ago and its workspace
- **WHEN** the sweep runs
- **THEN** the workspace directory is gone

#### Scenario: a recent deletion keeps the workspace {#sandbox/FR-1588/S2}
- **GIVEN** a project deleted 3 days ago
- **WHEN** the sweep runs
- **THEN** the workspace directory is unchanged

### Requirement: `sandbox/FR-1589` — the sweep never removes a live project's sources or data, and says what it freed

The sweep SHALL name its removals from an allow-list of three shapes: a slot's `_build`, a workspace's root `_build`, and a deleted project's workspace; a path of any other shape SHALL be refused before removal. It SHALL skip a workspace whose publish is running. Each pass SHALL log, per rule, the paths freed, the bytes freed and the workspaces skipped with the reason. A removal that fails SHALL be logged and SHALL NOT end the pass.

#### Scenario: a path outside the allow-list is refused {#sandbox/FR-1589/S1}
- **GIVEN** a rule that names `<workspace>/.git`
- **WHEN** the worker removes the rule's paths
- **THEN** nothing is removed and the refusal is logged

#### Scenario: a workspace mid-publish is skipped {#sandbox/FR-1589/S2}
- **GIVEN** an idle workspace whose record has a publish run in a non-terminal state
- **WHEN** the sweep runs
- **THEN** the workspace is unchanged and the log names it with the reason `publish running`

#### Scenario: a pass says what it freed {#sandbox/FR-1589/S3}
- **GIVEN** a sweep that removes one slot `_build` of a known size
- **WHEN** the pass ends
- **THEN** the log holds one line naming that path and the bytes freed
