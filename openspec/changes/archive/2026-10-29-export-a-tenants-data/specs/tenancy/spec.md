## ADDED Requirements

### Requirement: `tenancy/FR-031` — an organization's data exports to one archive

The platform SHALL export an organization's content, read from the same
declarations as the purge, to one archive with a JSONL file per resource,
its stored objects and a manifest, SHALL deliver it by a signed link that
expires and is scoped to that archive, and SHALL never include an
attribute Ash marks sensitive. At most one export per organization SHALL
run at a time, and owner requests SHALL be rate-limited.

#### Scenario: every purged resource is exported {#tenancy/FR-031/S1}
- **WHEN** an organization with rows in every tenant resource is exported
- **THEN** the archive has one JSONL file per resource the purge removes, and the manifest's counts match the rows

#### Scenario: secrets stay out {#tenancy/FR-031/S2}
- **WHEN** a resource has an attribute marked `sensitive?: true`
- **THEN** no line of its JSONL file has that attribute

#### Scenario: a missing object does not fail the export {#tenancy/FR-031/S3}
- **WHEN** a stored object the rows reference is absent from storage
- **THEN** the export finishes and the manifest lists the object under `missing_objects`

#### Scenario: a retried export resumes {#tenancy/FR-031/S4}
- **WHEN** the job fails after two resources and is retried
- **THEN** it continues from the third and the archive has each resource once

#### Scenario: a second request is refused {#tenancy/FR-031/S5}
- **WHEN** the owner requests an export while one runs, or within 24 hours of the last
- **THEN** the request is refused naming the running export or the next allowed time

### Requirement: `tenancy/FR-032` — the purge waits for the export

When an organization is offboarded, the platform SHALL export it before
the purge removes its rows, and the purge SHALL wait until the export has
finished or its failure is recorded.

#### Scenario: the purge waits {#tenancy/FR-032/S1}
- **WHEN** the purge's first pass starts while the pre-purge export runs
- **THEN** it snoozes and removes nothing until the export finishes

#### Scenario: a failed export does not block forever {#tenancy/FR-032/S2}
- **WHEN** the export fails past its attempts
- **THEN** the failure is recorded, operators are alerted, and the purge runs

### Requirement: `tenancy/FR-033` — every tenant resource declares its export treatment

A resource that declares `tenant_content` SHALL be exported, or SHALL
declare `export false` with a reason; a skip without a reason SHALL fail
compilation.

#### Scenario: a skip without a reason fails {#tenancy/FR-033/S1}
- **WHEN** a resource declares `export false` with no reason
- **THEN** compilation fails naming the resource
