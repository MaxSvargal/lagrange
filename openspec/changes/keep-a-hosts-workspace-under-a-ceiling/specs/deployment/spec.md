## ADDED Requirements

### Requirement: `deployment/FR-357` - a loop host keeps its scratch space under a ceiling

The `loop_host` role SHALL remove the loop's and the gates' temporary
directories older than 1 day, SHALL run each loop account's `gc` and its
worktree age rule (`coding-loop/FR-353`) and prune its container build
cache and unused images older than 2 days once a day, and SHALL cap the
system journal at `loop_host_journal_max` (default 500M). The daily
timer SHALL run once per loop account through `lagrange-as`, so each
account sweeps the temporary directories, worktrees and container cache
it owns. The run SHALL write to the journal each path it could not
remove with its owner, and the role SHALL make the files it installs
under the loop's checkouts (such as the Ansible collections) owned by the
loop account that uses them, not by root. A second converge SHALL change
nothing.

#### Scenario: the rules on a converged host {#deployment/FR-357/S1}
- **GIVEN** the role's Molecule scenario
- **WHEN** it converges
- **THEN** the tmpfiles rules, the daily timer per loop account and the journald limit are in place

#### Scenario: an old temporary directory {#deployment/FR-357/S2}
- **GIVEN** the converged scenario with a `/tmp/gl-old` directory 2 days old and a `/tmp/gl-new` directory 1 hour old
- **WHEN** the tmpfiles clean runs
- **THEN** `/tmp/gl-old` is gone and `/tmp/gl-new` stays

#### Scenario: two accounts' temporary directories {#deployment/FR-357/S4}
- **GIVEN** two loop accounts that each own a `/tmp/gl-*` directory older than 1 day
- **WHEN** the daily timer runs
- **THEN** both are gone

#### Scenario: idempotent {#deployment/FR-357/S3}
- **GIVEN** the converged scenario
- **WHEN** it converges again
- **THEN** no task reports a change
