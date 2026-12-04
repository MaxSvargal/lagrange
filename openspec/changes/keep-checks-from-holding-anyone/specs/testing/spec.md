## ADDED Requirements

### Requirement: `testing/FR-1834` - a new strict gate enters with a baseline

When a commit adds a gate step, or a rule to an existing step, the step SHALL record the findings the base has for it
as its baseline, one finding key per line (the rule, the path, a hash of the finding line's text), in the same commit.
A run of the step SHALL fail only on a finding whose key is not in its baseline, and SHALL name each such finding. A
baseline key whose finding is gone SHALL be reported for removal, and the step's `--write` SHALL only remove keys,
never add them. A baseline SHALL be a source of the debt ledger (`testing/FR-1439`).

#### Scenario: old findings do not turn the base red {#testing/FR-1834/S1}
- **GIVEN** a base with 40 findings of a rule `strict_x`, and a commit that adds `strict_x` to the step with its baseline
- **WHEN** the step runs on the next commit, which adds no finding
- **THEN** the step is green and names the 40 baseline findings only as a count

#### Scenario: a new finding is red {#testing/FR-1834/S2}
- **GIVEN** the step of S1
- **WHEN** a commit adds one finding of `strict_x` in a new file
- **THEN** the step fails naming that one finding

#### Scenario: the baseline only shrinks {#testing/FR-1834/S3}
- **GIVEN** the step of S1, and a commit that removes 3 of the 40 findings and adds one
- **WHEN** the step runs with `--write`
- **THEN** the baseline holds 37 keys, the added finding is not in it, and the step fails on it
