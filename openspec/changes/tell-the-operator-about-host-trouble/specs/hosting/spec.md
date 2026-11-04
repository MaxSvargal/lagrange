## ADDED Requirements

### Requirement: `sandbox/FR-305` — a failed sandbox or one stuck starting alerts the operators

Each minute the platform SHALL count the sandboxes recorded `failed` by a
host cause and those recorded `starting` for longer than the start's
hold, and SHALL keep one operator alert firing while either count is
above zero. A sandbox recorded `failed` by the tenant's cause, such as
`:application_failed`, SHALL NOT be counted. The alert SHALL name both
counts. A change in the counts SHALL resolve the alert and fire one that
names the new counts, and counts of zero SHALL resolve it.

#### Scenario: a failed sandbox and one starting past the hold are counted {#sandbox/FR-305/S1}

- **WHEN** one sandbox is recorded `failed` by a host cause, one `failed` with `:application_failed`, and another has been `starting` for longer than the hold
- **THEN** the count names one failed and one stuck sandbox
- **AND** a sandbox that began starting within the hold is not counted

#### Scenario: a stranded count fires an operator alert and none resolves it {#sandbox/FR-305/S2}

- **WHEN** a sandbox is recorded `failed` with `:application_failed`, then another is recorded `failed` by a host cause, then another stays `starting` past the hold, then the host-cause one is destroyed and the other is within the hold
- **THEN** the first count fires no alert
- **AND** the second fires one naming one failed sandbox
- **AND** the third resolves it and fires one naming one failed and one starting
- **AND** the fourth, with nothing stranded, resolves it and fires none

#### Scenario: the minute's application check moves the alert {#sandbox/FR-305/S3}

- **WHEN** the minute's application check runs while a sandbox is recorded `failed`
- **THEN** the stranded alert fires
- **AND** a check of one sandbox, for the edge's fallback, leaves the alert alone
