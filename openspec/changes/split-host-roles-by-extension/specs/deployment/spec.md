## ADDED Requirements

### Requirement: `deployment/FR-095` — a product's host playbook is derived from its extensions

The host playbook SHALL apply the kernel's roles, then the roles of each
extension the product registers in registration order, then the roles of
each library the product depends on, then the product's own roles. A role
whose extension the product does not register SHALL NOT run. Deriving the
playbook again from the same declaration SHALL produce the same files. The host scripts SHALL find the product and its playbook from the
product's host configuration, whatever the working directory.

#### Scenario: axonn's playbook is unchanged {#deployment/FR-095/S1}
- **WHEN** the playbook is derived for axonn's declaration
- **THEN** its role list equals today's `ops/ansible/site.yml` order

#### Scenario: a product without hosting gets no sandbox roles {#deployment/FR-095/S2}
- **WHEN** the playbook is derived for a product that does not register hosting
- **THEN** it contains no sandbox slice, gateway or sandbox database role
- **AND** it contains confinement's generic part, which bwrap users need

#### Scenario: a script runs from any directory {#deployment/FR-095/S3}
- **WHEN** `pg-upgrade.sh` runs from a directory other than the product root
- **THEN** it reads the product's playbook from the product's host configuration

#### Scenario: a library's roles follow the dependency {#deployment/FR-095/S4}
- **WHEN** the playbook is derived for a product that depends on `lagrange_browser` and registers no extension that ships browser roles
- **THEN** the browser role runs after the extension roles

#### Scenario: a committed playbook that drifted is reported {#deployment/FR-095/S5}
- **WHEN** the playbook is derived twice from one declaration, and then once with `--check` after the committed `site.yml` was edited by hand
- **THEN** the two runs write identical files
- **AND** the check run exits non-zero naming `site.yml`
