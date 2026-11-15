## ADDED Requirements

### Requirement: `deployment/FR-405` - the loop host's apt packages are the platform's, the extensions' and the host's, merged

The base role SHALL install `lagrange_base_packages + lagrange_base_extra_packages + lagrange_base_host_packages`. A roles manifest MAY name `packages:`, a list of apt packages. The loop play SHALL set `lagrange_base_extra_packages` to the manifests' lists concatenated in manifest order, each package once, and a manifest whose extension the product does not register SHALL add none. `lagrange_base_host_packages` SHALL default to `[]` in the base role, SHALL be set by no generated play, and is for an inventory's `group_vars`.

#### Scenario: the loop play merges every registered manifest's packages {#deployment/FR-405/S1}
- **GIVEN** the kernel's manifest, a registered extension naming `ghostscript` and `zip`, and a product manifest naming `qpdf` and `poppler-utils`
- **WHEN** the loop play is derived
- **THEN** its `lagrange_base_extra_packages` holds the kernel's packages, `ghostscript`, `qpdf` and `poppler-utils`, each once, in that order
- **AND** an extension the product does not register adds nothing

#### Scenario: no generated play sets the host part {#deployment/FR-405/S2}
- **WHEN** the loop play is derived
- **THEN** it does not set `lagrange_base_host_packages`
- **AND** the base role's default for it is the empty list

#### Scenario: the apt task installs the sum {#deployment/FR-405/S3}
- **GIVEN** an inventory setting `lagrange_base_host_packages` to `qpdf` and `poppler-utils`
- **WHEN** the base role's apt task is read
- **THEN** it installs the base list, the play's list and the host's list together
