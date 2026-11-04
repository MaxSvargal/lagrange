## ADDED Requirements

### Requirement: `deployment/FR-218` — the pooler's lookup role logs in with what the pooler presents

A converge SHALL leave the pooler's lookup role able to log in at the pooler's upstream address with the password the pooler presents for it, which is the secret file's value without surrounding whitespace. It SHALL set that role's password only when the login fails, and SHALL fail when the login still fails after it.

#### Scenario: a lookup role holding another password is repaired {#deployment/FR-218/S1}
- **WHEN** a host converges whose lookup role holds a password other than the one the pooler presents
- **THEN** the lookup role logs in at the pooler's upstream address with the presented value
- **AND** a sandbox role then authenticates through the pooler

#### Scenario: a host in step is left alone, and a check run only reports {#deployment/FR-218/S2}
- **WHEN** a host converges whose lookup role already logs in with the presented value, or a host whose role does not is converged with `--check`
- **THEN** the first sets no password and reports no change
- **AND** the check run reports one pending change and sets no password

#### Scenario: a lookup role that still cannot log in fails the converge {#deployment/FR-218/S3}
- **WHEN** the lookup role cannot log in with the presented value after the converge
- **THEN** the converge fails, naming the role, the address and the secret file, and prints no password
