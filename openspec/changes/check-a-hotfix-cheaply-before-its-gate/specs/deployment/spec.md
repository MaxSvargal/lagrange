## ADDED Requirements

### Requirement: `deployment/FR-1932` - a hotfix's merged tree passes its precommit before its selected tests run

The hotfix check of `deployment/FR-1683` SHALL first run
`lagrange-lane-gate REPO precommit --wait --commit=TIP` on the merged tree,
through the same retry loop, and SHALL start `step:affected` (and
`step:source_rules` where `deployment/FR-1683` asks for it) only after
that precommit exits 0. A precommit that exits 1 SHALL count as a red
check: nothing lands, no other gate of that check starts, the branch is
kept, and the log line is `HOTFIX-RED NAME STEPS -`, where STEPS are the
precommit's failed steps. A recheck after main moved SHALL run the
precommit again before the selected tests.

#### Scenario: a red precommit lands nothing and starts no test run {#deployment/FR-1932/S1}
- **GIVEN** a sandbox whose `lane/w` merges cleanly onto main, and a stub gate that answers 1 to `precommit` with a summary row `  boundary.packages  FAILED  12.3` and 0 to everything else
- **WHEN** `hotfix w1 lane/w` runs and its background job ends
- **THEN** the gate was called once, with `precommit --wait --commit=SHA`, main and `lane/w` are unchanged, and the log holds `HOTFIX-RED w1 boundary.packages -`

#### Scenario: a green precommit hands over to the selected tests {#deployment/FR-1932/S2}
- **GIVEN** the sandbox of S1 and a stub gate that answers 0 to every call
- **WHEN** `hotfix w2 lane/w` runs and its background job ends
- **THEN** the gate's calls were, in order, `precommit --wait --commit=SHA`, `step:affected --wait --commit=SHA` and `prepush --wait --commit=SHA`, and main is SHA

#### Scenario: a precommit with no verdict is tried again, never skipped {#deployment/FR-1932/S3}
- **GIVEN** the sandbox of S1 and a stub gate that answers 75 to the first two `precommit` calls and 0 to every later call, with `TRAINQ_HOTFIX_RETRY_S=0`
- **WHEN** `hotfix w3 lane/w` runs and its background job ends
- **THEN** `precommit` was called three times before the first `step:affected` call, and main is SHA
