## ADDED Requirements

### Requirement: `verification/FR-1182` - a changed file holding a credential fails the gate

A `secrets` gate step SHALL scan the changed files that still exist, both tracked and untracked but not ignored, with the gitleaks version `mise.toml` pins. It SHALL use gitleaks' default rules extended by the repository's `.gitleaks.toml`. A finding SHALL fail the step and SHALL name the file, the line and the rule. The matched value SHALL appear in no output, catch-ledger row or event. Each allowlist entry in `.gitleaks.toml` SHALL carry a non-empty `description`, and an entry without one SHALL fail the step, naming the entry. When gitleaks is not on the PATH, the step SHALL end skipped with the command that installs it, and SHALL NOT fail the gate. The product preset's precommit SHALL include the step.

#### Scenario: a key in a changed file {#verification/FR-1182/S1}
- **GIVEN** a fixture repository with gitleaks installed and an untracked file holding an AWS access key id shape
- **WHEN** the gate runs the `secrets` step
- **THEN** the step fails naming the file, its line and the rule, and neither its output nor its catch-ledger row holds the key

#### Scenario: an allowlisted fixture {#verification/FR-1182/S2}
- **GIVEN** the file of S1 under a path that a `.gitleaks.toml` allowlist names, with a `description`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: an allowlist without a reason {#verification/FR-1182/S3}
- **GIVEN** the state of S2 with the allowlist's `description` removed
- **WHEN** the step runs
- **THEN** it fails naming the allowlist entry

#### Scenario: no gitleaks on the machine {#verification/FR-1182/S4}
- **GIVEN** a PATH without gitleaks
- **WHEN** the step runs
- **THEN** it ends skipped with the install command and the gate's result does not count it as a failure

#### Scenario: the preset carries the step {#verification/FR-1182/S5}
- **WHEN** `Gatehouse.Preset.steps(:product, :precommit)` is read
- **THEN** it holds `secrets`

### Requirement: `verification/FR-1183` - a push is refused when its commits hold a credential

`mix gatehouse.secrets --range <from>..<to>` SHALL scan every commit in the range with the same rules as `verification/FR-1182`, and SHALL exit 1 naming the commit, file, line and rule of each finding, with the value redacted. `.githooks/pre-push` SHALL run it for each pushed `refs/heads/*` ref: over `<remote sha>..<local sha>`, or over the commits no remote-tracking ref reaches when the remote ref is new. A push SHALL be refused when the task finds a credential, or when gitleaks is not on the PATH, and the refusal SHALL print the command that installs it.

#### Scenario: a key added and removed inside the push {#verification/FR-1183/S1}
- **GIVEN** a branch whose first new commit adds a key and whose second removes it
- **WHEN** the branch is pushed to a bare fixture remote through the hook
- **THEN** the push is refused naming the first commit, and the remote ref does not move

#### Scenario: a new branch scans only its own commits {#verification/FR-1183/S2}
- **GIVEN** a new branch with two clean commits on top of a commit an older key sits in, which the remote already holds
- **WHEN** it is pushed through the hook
- **THEN** the push succeeds and the hook reports two commits scanned

#### Scenario: no gitleaks at push time {#verification/FR-1183/S3}
- **GIVEN** a PATH without gitleaks
- **WHEN** a branch is pushed through the hook
- **THEN** the push is refused and the hook prints the install command
