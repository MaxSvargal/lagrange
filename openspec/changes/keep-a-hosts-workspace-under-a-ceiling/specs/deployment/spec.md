## ADDED Requirements

### Requirement: `deployment/FR-357` - a loop host keeps its scratch space under a ceiling

The `loop_host` role SHALL remove the loop's and the gates' temporary
directories older than 1 day, SHALL run each loop account's `gc` and its
worktree age rule (`coding-loop/FR-350`) and prune its container build
cache and unused images older than 2 days once a day, and SHALL cap the
system journal at `loop_host_journal_max` (default 500M). A second
converge SHALL change nothing.

#### Scenario: the rules on a converged host {#deployment/FR-357/S1}
- **GIVEN** the role's Molecule scenario
- **WHEN** it converges
- **THEN** the tmpfiles rules, the daily timer per loop account and the journald limit are in place

#### Scenario: an old temporary directory {#deployment/FR-357/S2}
- **GIVEN** the converged scenario with a `/tmp/gl-old` directory 2 days old and a `/tmp/gl-new` directory 1 hour old
- **WHEN** the tmpfiles clean runs
- **THEN** `/tmp/gl-old` is gone and `/tmp/gl-new` stays

#### Scenario: idempotent {#deployment/FR-357/S3}
- **GIVEN** the converged scenario
- **WHEN** it converges again
- **THEN** no task reports a change
