## ADDED Requirements

### Requirement: `testing/FR-2170` - the lane guards run in one `mix gatehouse.step`

`mix gatehouse.step NAME,NAME...` SHALL run each named step in one VM, print each step's report as a run of that step alone prints it, and exit 1 when any step blocks. It SHALL refuse step arguments and `--files` with a name list. The `pre-commit` hook of `testing/FR-2064` and the plugin's `precommit.sh` SHALL run the `readonly` and `test_integrity` guards as one `mix gatehouse.step readonly,test_integrity`, and each refusal SHALL name every guard that blocked.

#### Scenario: one run gives the verdicts of two {#testing/FR-2170/S1}
- **GIVEN** fixture lane trees that are clean, edit a `readonly:` path, drop an assertion from a test, and do both
- **WHEN** `readonly`, `test_integrity` and `readonly,test_integrity` each run with `GATEHOUSE_ACTOR=agent`
- **THEN** on each tree the one run's exit status is the larger of the two and its report lines are the two runs' report lines in order

#### Scenario: a lane commit starts one guard run {#testing/FR-2170/S2}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook called `mix gatehouse.step` once, as `gatehouse.step readonly,test_integrity`
