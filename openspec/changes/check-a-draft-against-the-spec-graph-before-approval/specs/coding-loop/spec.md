## ADDED Requirements

### Requirement: `coding-loop/FR-565` - the steward approves a draft the graph check finds clean

When its policy lists the entry `approve_clean`, the steward SHALL approve a
draft whose graph check (`verification/FR-1343`) has no finding of any kind
at the current base, whose blast radius is not `critical`, and that its deny
list (`coding-loop/FR-368`) does not cover. It SHALL never approve a draft it
wrote (`coding-loop/FR-366`). The approval commit SHALL carry
`Approval-Rule: graph-clean` and the base it was checked on, and the decision
log SHALL hold one row with the same. A draft with a split (`verification/FR-1346`)
SHALL be split by `--write-split`, and its part A approved by the same rule.

#### Scenario: a clean draft is approved {#coding-loop/FR-565/S1}
- **GIVEN** a policy with `approve_clean`, and draft `f` whose graph check is clean and whose blast radius is `contained`
- **WHEN** the steward's pass runs
- **THEN** `f` is approved by one commit with `Approval-Rule: graph-clean` and the base, and the decision log holds one row naming `f`

#### Scenario: a draft with a finding or a critical radius is not {#coding-loop/FR-565/S2}
- **GIVEN** the policy of S1, draft `g` with one `unsure` contradiction, and draft `h` that is clean with blast radius `critical`
- **WHEN** the steward's pass runs
- **THEN** neither is approved, and the digest holds one entry for each naming why

#### Scenario: a partly blocked draft is split and its free part approved {#coding-loop/FR-565/S3}
- **GIVEN** the policy of S1 and draft `s` of `verification/FR-1346/S1`
- **WHEN** the steward's pass runs
- **THEN** `s-a` is approved with `Approval-Rule: graph-clean`, and `s-b` stays a draft

### Requirement: `coding-loop/FR-566` - each base move rechecks the open changes

After each move of the base, the steward SHALL run the graph check on every
approved or in-progress change whose delta names a requirement the move
changed, and add one digest entry for each blocking finding it has not
reported before, naming the change and the finding. A finding SHALL be
reported once until it is gone.

#### Scenario: a landing that makes an approved delta stale {#coding-loop/FR-566/S1}
- **GIVEN** approved change `k` that MODIFIES `coding-loop/FR-155`, and a landing that edits `FR-155`'s living text
- **WHEN** the steward's pass runs after the landing, and again after a second unrelated landing
- **THEN** the digest holds one `stale_delta` entry naming `k` and `coding-loop/FR-155`, not two
