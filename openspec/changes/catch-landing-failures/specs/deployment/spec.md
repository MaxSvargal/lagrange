## ADDED Requirements

### Requirement: `deployment/FR-429` - the host status names an over-reserved gateway and starts that wait too long

`lagrange-status` SHALL print a `sandbox-capacity` item read from the
serving release: it SHALL fail naming the gateway and both amounts when
an available gateway's reserved memory exceeds its total, SHALL warn
naming the count and the oldest wait when a start has waited longer than
the capacity hold, and SHALL be ok naming the free memory otherwise.
`mix host.status` and `mix host.probe` SHALL report the item, with
`mix host.logs` of the release as the next step of a failure. When the
release cannot answer, the item SHALL warn naming that, and a product
without hosting SHALL get no item.

#### Scenario: an over-reserved gateway fails the status {#deployment/FR-429/S1}
- **GIVEN** an available gateway with 9216 MB reserved of 4600 MB
- **WHEN** `lagrange-status` runs
- **THEN** its `sandbox-capacity` item fails naming the gateway, `9216` and `4600`
- **AND** `mix host.status` reports it with `mix host.logs` as its next step

#### Scenario: starts waiting past the hold warn {#deployment/FR-429/S2}
- **GIVEN** a gateway with room below its total and three starts waiting, the oldest longer than the hold
- **WHEN** `lagrange-status` runs
- **THEN** the item warns naming `3` waiting and the oldest wait

#### Scenario: a release that cannot answer {#deployment/FR-429/S3}
- **GIVEN** a release whose sandbox launch tool has no `capacity` subcommand
- **WHEN** `lagrange-status` runs
- **THEN** the item warns that the release does not report capacity, and the status exit code is that of the other items
