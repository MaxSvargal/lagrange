## ADDED Requirements

### Requirement: `deployment/FR-122` — one variable for each platform setting

Each platform setting SHALL have one environment variable, named `LAGRANGE_*` unless
the ecosystem already names that setting. A product's own variables SHALL be named after
the product and SHALL NOT carry a platform setting. A platform setting SHALL NOT share a
variable with the contract of a generated app. The generated playbook SHALL write exactly
the variables the name table lists.

#### Scenario: the playbook and the table agree {#deployment/FR-122/S1}
- **WHEN** the playbook is generated for a product
- **THEN** each platform variable it writes is in the table, and each required one is written

#### Scenario: the doctor names a stray {#deployment/FR-122/S2}
- **WHEN** a product's host sets a former name for a platform setting
- **THEN** the doctor reports the former name and its replacement

#### Scenario: the tenant cluster stays apart from the platform's database {#deployment/FR-122/S3}
- **WHEN** a host holds both the platform's database and the tenant cluster
- **THEN** the platform connects through its own variables, generated apps through theirs, and neither name resolves to the other's server

### Requirement: `deployment/FR-123` — old names stay only where a deployed app needs them

A package SHALL NOT read an `AXONN_*` variable, except `lagrange_hosting` writing the
persisted contract of apps it already generated. A rename SHALL write the old and new
variable for one deploy, then the old one SHALL leave the playbook. The old-name table
SHALL hold no window row past its date.

#### Scenario: a package reads an old name {#deployment/FR-123/S1}
- **WHEN** a package outside `lagrange_hosting` reads an `AXONN_*` variable
- **THEN** the old-name gate fails and names the file and line

#### Scenario: a deploy over a rename {#deployment/FR-123/S2}
- **WHEN** a product deploys for the first time on a release that renames a variable
- **THEN** the host holds both names during that deploy, and the next playbook holds only the new one
