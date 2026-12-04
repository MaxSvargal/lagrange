## ADDED Requirements

### Requirement: `testing/FR-1496` - a red the newest nightly proof of main shares is a base finding

When a suite step of a branch's `prepush` fails a test file, the newest
`green-full` record of the base's mirror failed the same file, and the
branch's diff from the base changes no file of that test file's closure, the
step SHALL report the file under base findings with the nightly's tip and
log, and SHALL NOT fail for it. A failure in a file whose closure the diff
changes SHALL fail the step. A record older than the base's tip by more than
one day, or one the step cannot read, SHALL name no base finding.

#### Scenario: main's own red does not fail a hotfix {#testing/FR-1496/S1}
- **GIVEN** a nightly record of main that failed test file `t`, and a branch whose diff touches no file of `t`'s closure and whose prepush fails `t`
- **WHEN** the suite step ends
- **THEN** it passes, and its report lists `t` under base findings with the nightly's tip

#### Scenario: a red in a touched closure is the branch's {#testing/FR-1496/S2}
- **GIVEN** the same record, and a branch whose diff changes a file in `t`'s closure
- **WHEN** the suite step fails `t`
- **THEN** the step fails
