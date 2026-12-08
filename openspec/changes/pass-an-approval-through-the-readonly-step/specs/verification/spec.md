## ADDED Requirements

### Requirement: `verification/FR-9139` - the readonly step passes what an approval wrote

The `readonly` step SHALL pass, for every actor, a read-only path under the directory `<changes>/C/` of an open change `C` (never under `<changes>/archive/`) when the working tree holds it as HEAD does and every commit between the fork and HEAD that changes it leaves there exactly the content, or the absence, that `Gatehouse.OpenSpec.Approve` writes there when it approves, with `reapprove: true` and without `narrow:`, the open changes whose directories that commit touches, run over a copy of that commit's parent tree. The step SHALL judge by that content alone, never by a commit trailer, the commit's author or an environment switch, so a person's and an orchestrator's approval pass alike. Every other change to a read-only path SHALL stay a finding, and a path whose replay fails or cannot be judged SHALL stay a finding.

#### Scenario: a genuine approval commit passes {#verification/FR-9139/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/.openspec.yaml` and `openspec/changes/*/contract.yaml`, and a base holding the draft change `c` with `proposed/contract.yaml`
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --commit` wrote, by a person `persons:` does not list, and an agent runs the `readonly` step
- **THEN** it passes

#### Scenario: an approval commit with an extra contract edit blocks {#verification/FR-9139/S2}
- **GIVEN** the base of S1
- **WHEN** the approval commit also changes a line of `openspec/changes/c/contract.yaml` that the approval did not write
- **THEN** the step blocks naming `openspec/changes/c/contract.yaml` and not `.openspec.yaml`

#### Scenario: an approval commit touching an archived change blocks {#verification/FR-9139/S3}
- **GIVEN** the base of S1 and `readonly:` also holding `openspec/changes/archive/**`, the base holding the archived change `2026-12-01-old`
- **WHEN** the approval commit also changes a file of `openspec/changes/archive/2026-12-01-old/`
- **THEN** the step blocks naming that file

#### Scenario: an orchestrator's approval passes {#verification/FR-9139/S4}
- **GIVEN** the base of S1
- **WHEN** the branch holds the commit `mix gatehouse.openspec.approve c --by orchestrator --commit` wrote, trailer `Approved-By: orchestrator`
- **THEN** the step passes
