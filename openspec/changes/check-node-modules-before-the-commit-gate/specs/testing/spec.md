## ADDED Requirements

### Requirement: `testing/FR-1839` - the commit gate checks installed packages before it runs

Before `Gatehouse.CommitGate` judges a staged tree that has no recorded `precommit` verdict, it SHALL apply the check of `testing/FR-1295`: each directory of a tracked `package.json` in the installed set has a `node_modules` directory. When one does not, the gate SHALL refuse the commit without running a step, SHALL record no verdict, and SHALL name each missing directory and the fix `npm ci --prefix <dir>`. The hand-back and the commit gate SHALL share one implementation of the check.

#### Scenario: a missing install refuses at once and records nothing {#testing/FR-1839/S1}
- **GIVEN** a checkout that tracks `assets/package.json`, has no `assets/node_modules`, and has no verdict on the staged tree
- **WHEN** the commit gate runs
- **THEN** it refuses naming `assets` and `npm ci --prefix assets`, no step ran, and `verdicts.jsonl` holds no row for the tree

#### Scenario: after the install the tree is judged {#testing/FR-1839/S2}
- **GIVEN** the checkout of S1 after `assets/node_modules` is created
- **WHEN** the commit gate runs
- **THEN** it judges the tree and records its verdict
