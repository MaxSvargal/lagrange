## ADDED Requirements

### Requirement: `verification/FR-1380` - a new draft declares the metric it moves

A change's `.openspec.yaml` SHALL declare the metric it moves as `metric: NAME DIRECTION`, NAME matching `[a-z][a-z0-9_]*` and DIRECTION being `lower` or `higher`. With `openspec: [metric_from: DATE]`, `mix gatehouse.openspec.check` SHALL fail, naming the change, on each draft whose `created:` is on or after DATE and whose `metric:` is missing or malformed, and `mix gatehouse.openspec.approve` SHALL refuse such a draft with the rule `approve.no_metric` and approve nothing. A draft created before DATE, a change that is not a draft, and a tree with no `metric_from` SHALL be judged by neither. A split follow-up (`coding-loop/FR-651`) SHALL carry its parent's line.

#### Scenario: a new draft without a metric fails the check {#verification/FR-1380/S1}
- **GIVEN** `metric_from: "2026-11-21"` and a draft created 2026-11-21 with no `metric:` line
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding naming the draft and `metric:`

#### Scenario: a malformed metric fails the check {#verification/FR-1380/S2}
- **GIVEN** `metric_from: "2026-11-21"` and drafts created 2026-11-22 with `metric: Turn Time lower` and `metric: turn_time faster`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails with one finding for each, and a draft with `metric: turn_time lower` has none

#### Scenario: an older draft and an approved change are not judged {#verification/FR-1380/S3}
- **GIVEN** `metric_from: "2026-11-21"`, a draft created 2026-11-20 and an approved change created 2026-11-22, both without `metric:`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports no metric finding

#### Scenario: approve refuses a draft without its metric {#verification/FR-1380/S4}
- **GIVEN** `metric_from: "2026-11-21"` and a valid draft created 2026-11-21 with no `metric:` line
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it refuses with `approve.no_metric`, and the draft's status and contract are unchanged
