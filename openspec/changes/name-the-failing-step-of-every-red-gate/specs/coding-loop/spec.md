## ADDED Requirements

### Requirement: `coding-loop/FR-1672` - a red gate is judged by the step its log shows red

A red gate output with no JSON step line, no summary line and no compile failure SHALL be a finding of the step its log shows red, with that step's first lines as the message: the lane gate's `lane-gate: red step STEP: LINES` line, a gatehouse `red: STEP failed after` line and its `STEP failed:` block, a refusal before the first step and its reason, the failed test lanes and the first failing test, or the rows above a product step's `violations: N` that share the last row's source, named by `NAME: violations: N`'s NAME, else by that source. It SHALL be a harness fault (`coding-loop/FR-525`) only when the log shows none of these. A seat output (`coding-loop/FR-796`) SHALL keep its rerun here; a rerun that still names no JSON step SHALL be the finding of its red step, and a harness fault only when it shows none.

#### Scenario: the change 234 log is named by its rows {#coding-loop/FR-1672/S1}
- **GIVEN** a seat output whose log ends with six `config/cyrillic_baseline.tsv: ...` rows over `violations: 6`
- **WHEN** the loop parses it and the rerun here still names no JSON step
- **THEN** the check's one finding is step `config/cyrillic_baseline.tsv` with the six rows as its message, not a harness fault; a log with no red step still parks as harness
