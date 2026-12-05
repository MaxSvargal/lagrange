## MODIFIED Requirements

### Requirement: `operators/FR-020` — every admin page of one tenant's record records the read

An operator opening an admin page that shows one record belonging to a tenant SHALL record the operator, the page and the tenant, once per operator, page and tenant per hour (`operators/FR-004`), whichever screen shows it: the record is recorded by the base every admin resource screen is built on, so a screen added later is recorded without asking. A page of a record no tenant owns SHALL NOT be recorded as a tenant read. Opening the audit log, its list or the page of one of its entries SHALL be recorded the same way, with no tenant named.

#### Scenario: a subscription's page records the read {#operators/FR-020/S1}

- **WHEN** an operator opens the page of a customer tenant's subscription
- **THEN** one `read` entry names the operator, that page and the subscription's tenant

#### Scenario: a reopened page records nothing more {#operators/FR-020/S2}

- **WHEN** the operator opens the same page again within the hour, and then another tenant's subscription
- **THEN** the first page has one entry, and the other subscription has its own

#### Scenario: a record no tenant owns is not a tenant read {#operators/FR-020/S3}

- **WHEN** an operator opens the page of a plan
- **THEN** no `read` entry is written

#### Scenario: opening the audit log records the read {#operators/FR-020/S4}

- **WHEN** an operator opens the audit log
- **THEN** one `read` entry names the operator and the log's page, with no tenant, and a second opening within the hour adds none

#### Scenario: opening one entry's page records the read {#operators/FR-020/S5}

- **WHEN** an operator opens the page of one audit entry
- **THEN** one `read` entry names the operator and that page, with no tenant
