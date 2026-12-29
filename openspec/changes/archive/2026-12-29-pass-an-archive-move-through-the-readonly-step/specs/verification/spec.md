## ADDED Requirements

### Requirement: `verification/FR-9155` - the readonly step passes what an archive wrote

The `readonly` step SHALL pass, for every actor, a read-only path that the archive of a change `C` explains, judged by the diff alone and never by an environment switch or a trailer: a file `<changes>/C/X` the diff deletes, or `<changes>/archive/<YYYY-MM-DD>-C/X` it adds, where the working tree's `<changes>/archive/<YYYY-MM-DD>-C/X` holds exactly the content the base holds at `<changes>/C/X`, the base holding `<changes>/C/` and not that archive directory, and the working tree holding that archive directory and not `<changes>/C/`; and a path under `<root>/specs/` whose working-tree content, or absence, equals what `Gatehouse.OpenSpec.Archive` writes there when it archives each such `C`, as the working tree's archive directory holds it, in a copy of the base's OpenSpec tree. Every other change to a read-only path in the same diff SHALL stay a finding, and a path that cannot be judged SHALL stay a finding.

#### Scenario: a pure move into the archive passes {#verification/FR-9155/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml` and `openspec/changes/archive/*/contract/**`, and a base holding the change `c` with `contract.yaml` and `contract/c_test.exs`
- **WHEN** an agent's diff moves `openspec/changes/c/` to `openspec/changes/archive/2026-12-08-c/` with every file unchanged and the `readonly` step runs
- **THEN** it passes

#### Scenario: a contract edited in the move blocks {#verification/FR-9155/S2}
- **GIVEN** the base of S1
- **WHEN** the diff moves the change and also changes `contract/c_test.exs` in its archived copy
- **THEN** the step blocks naming `openspec/changes/archive/2026-12-08-c/contract/c_test.exs` and not `contract.yaml`

#### Scenario: specs synced by the archive pass {#verification/FR-9155/S3}
- **GIVEN** `readonly:` also holding `openspec/specs/**`, and a change `c` whose delta adds a requirement to `openspec/specs/orders/spec.md`
- **WHEN** the diff is what `Gatehouse.OpenSpec.Archive` wrote archiving `c` and the step runs
- **THEN** it passes

#### Scenario: a spec edit the archive did not write blocks {#verification/FR-9155/S4}
- **GIVEN** the archive of S3
- **WHEN** the diff also changes one line of `openspec/specs/orders/spec.md` that the delta does not write
- **THEN** the step blocks naming `openspec/specs/orders/spec.md`
