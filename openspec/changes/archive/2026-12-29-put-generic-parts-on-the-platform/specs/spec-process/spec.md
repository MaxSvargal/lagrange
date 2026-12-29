## MODIFIED Requirements

### Requirement: `verification/FR-058` — a platform proposal names its consumers

Every change whose `.openspec.yaml` has `status: draft` SHALL declare a
`level:` of `platform`, `product`, `structure` or `process`. A change at
`level: platform` SHALL have a `## Consumers` section in its
`proposal.md`. The section either lists at least two consumers, or one
consumer and a `Generic:` line that is not empty, the first consumer
naming a path that exists relative to the repository root or to a
directory `openspec: [consumer_roots:]` names, and holds a `Cost:` line
and an `Escape hatch:` line; or it reads `one (incubating)` and neither
the proposal nor `tasks.md` names a `packages/<name>/lib` path. A
relative consumer root SHALL resolve against the main checkout of the
repository, so a linked worktree resolves it as the main checkout does
wherever the worktree sits. A path whose consumer root is not on disk
SHALL be reported as `not checked: <root>` and SHALL neither pass nor
fail. The check reads each change's `proposal.md` beside its
`.openspec.yaml`. `Gatehouse.OpenSpec.Consumers` SHALL find every change
that fails, and `mix gatehouse.openspec.check` SHALL run it.

#### Scenario: a draft platform proposal without consumers fails {#verification/FR-058/S1}
- **WHEN** the check reads a draft at `level: platform` whose proposal has no `## Consumers` section, a draft with no `level:`, and a draft at `level: product`
- **THEN** it fails, naming the first two and not the third

#### Scenario: consumers must be two, real and costed {#verification/FR-058/S2}
- **WHEN** the check reads three platform drafts: one naming one consumer, one whose first consumer's path does not exist, and one naming two consumers (the first an existing file) with `Cost:` and `Escape hatch:` lines
- **THEN** it fails naming the first two and not the third

#### Scenario: an incubating proposal stays out of the packages, and approved changes are not read {#verification/FR-058/S3}
- **WHEN** the check reads a platform draft whose section reads `one (incubating)`, an approved change with no `level:`, and a second incubating draft whose `tasks.md` names `packages/lagrange_engine/lib/lagrange/engine/x.ex`
- **THEN** it fails naming only the third

#### Scenario: a consumer root that is not checked out {#verification/FR-058/S4}
- **GIVEN** `consumer_roots: ["../shop"]` and no `../shop` directory
- **WHEN** the check reads a platform draft whose first consumer names `apps/shop/lib/shop.ex`, with `Cost:` and `Escape hatch:` lines
- **THEN** it does not fail, and reports `not checked: ../shop` naming the path

#### Scenario: one consumer and a Generic line pass {#verification/FR-058/S5}
- **WHEN** the check reads three platform drafts with `Cost:` and `Escape hatch:` lines: one naming one existing consumer and a `Generic:` line with text, one naming one consumer and an empty `Generic:` line, and one naming no consumer and a `Generic:` line
- **THEN** it fails naming the second and third and not the first

