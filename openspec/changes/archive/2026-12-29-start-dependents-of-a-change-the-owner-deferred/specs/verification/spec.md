## ADDED Requirements

### Requirement: `verification/FR-10634` - a dependency the person defers by scope does not hold its dependent

A change's `.openspec.yaml` MAY set `hold_kind:` beside `hold:`. A hold SHALL be a scope deferral when `hold_by:` is `person` or absent and `hold_kind:` is `scope`, or, with no `hold_kind:`, when `hold:` contains "deferred to v", "not needed for release", "отложено владельцем" or "не нужно для релиза", case aside. The roadmap SHALL leave a dependency that is not met (`verification/FR-1293`) on a change under a scope deferral out of the dependent's unmet dependencies, so it decides neither the dependent's state nor its wave, and SHALL give it in the row's `starts_without` with the hold text and in the waiting reasons as "is deferred by the owner, HOLD". The dependent's open tasks whose text names the deferred change as a whole word SHALL stay held by it (`verification/FR-9123`). Any other hold SHALL leave the dependency rule as it is, and `rule: :archived` SHALL read every open dependency as unmet.

#### Scenario: a scope deferral does not hold its dependent {#verification/FR-10634/S1}
- **GIVEN** approved `goldens` with an open task and `hold: 1C parity goldens, deferred to v3 by the owner`, and approved `reports` depending on it with task 1.1 naming `lib/report.ex` and task 1.2 marked `{after: goldens}`
- **WHEN** the roadmap is built and the readiness check reads `reports`
- **THEN** `reports` is startable in wave 0, `starts_without` gives `goldens` with the hold, 1.2 is held by `goldens` with the reason "is deferred by the owner, ..." and 1.1 is free, and no dependency finding names `reports`

#### Scenario: a hold that is not a scope deferral keeps holding {#verification/FR-10634/S2}
- **GIVEN** the tree of S1 with the hold "the build is broken", or "deferred to v3" with `hold_kind: fault`, or "deferred to v3" with `hold_by: orchestrator`
- **WHEN** the roadmap is built
- **THEN** `reports` waits on `goldens` and its `starts_without` is empty
