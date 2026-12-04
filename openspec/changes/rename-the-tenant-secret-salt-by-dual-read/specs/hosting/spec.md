## ADDED Requirements

### Requirement: `sandbox/FR-1577` - a tenant's secret key derives under the label its credential records

Each sandbox credential SHALL record the label its application's
`secret_key_base` derives under. A credential issued from this change on
SHALL record the neutral label `secret_key_base `, and every credential
issued before SHALL record the label it was derived under. The derived
key of an existing credential SHALL NOT change until the credential is
reissued.

#### Scenario: an existing tenant keeps its key {#sandbox/FR-1577/S1}
- **GIVEN** a credential issued before the migration, and its key taken then
- **WHEN** the migration runs and the key is derived again
- **THEN** the key is the same

#### Scenario: a new credential uses the neutral label {#sandbox/FR-1577/S2}
- **WHEN** a sandbox is provisioned after the migration
- **THEN** its credential records `secret_key_base ` and its key is the HMAC under that label

#### Scenario: a reissue moves a tenant {#sandbox/FR-1577/S3}
- **GIVEN** a sandbox whose credential records the old label
- **WHEN** its credential is reissued
- **THEN** the new credential records the neutral label
