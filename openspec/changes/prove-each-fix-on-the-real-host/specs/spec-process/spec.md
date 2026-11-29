## ADDED Requirements

### Requirement: `verification/FR-1601` - a change with a metric is done only when its probe passes on the host

A change whose `.openspec.yaml` `created:` date is on or after the day this requirement lands, and whose `proposal.md` has a `## Metric` section, SHALL hold in that section one `Probe:` line and one `Owner:` line. `Probe:` names a read-only command in backticks and the host it runs on, or reads `none: <reason>` for a `level: process` change only. `Owner:` names a role the loop config knows. The change's `tasks.md` SHALL end with a task marked `{probe}`. That task SHALL be ticked only with a `Probe-result:` note under it holding a date, the host, `exit 0` and the command's first output line, with a date later than the newest commit carrying the change's `Change:` trailer. `mix openspec.check` SHALL report each missing line or task as a finding naming the change. `mix gatehouse.openspec.archive_ready` SHALL give `probe task not ticked` as a reason while the probe task is unticked. A change created before that day SHALL get no finding.

#### Scenario: a new draft with a metric and no probe {#verification/FR-1601/S1}
- **GIVEN** a fixture change created on the landing day whose proposal has `## Metric` with a figure but no `Probe:` and no `Owner:` line, and one created the day before with the same text
- **WHEN** `mix openspec.check` runs on the fixture tree
- **THEN** it reports the first change, naming both missing lines and the missing `{probe}` task, and reports nothing for the older change

#### Scenario: a probe tick needs a result dated after the change's code {#verification/FR-1601/S2}
- **GIVEN** a change whose `{probe}` task is ticked, once with no `Probe-result:` note, once with a note dated before the newest `Change:` commit of the change, once with a note dated after it showing `exit 0`
- **WHEN** the tick check reads each tasks file
- **THEN** the first two ticks are refused, naming the missing or early result; the third is accepted

#### Scenario: archive waits for the probe {#verification/FR-1601/S3}
- **GIVEN** a change with every task ticked except its `{probe}` task
- **WHEN** `mix gatehouse.openspec.archive_ready CHANGE` runs
- **THEN** it exits 1 with the reason `probe task not ticked`, and exits 0 once the probe task is ticked with a valid result
