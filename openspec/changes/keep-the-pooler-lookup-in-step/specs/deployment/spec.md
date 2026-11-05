## ADDED Requirements

### Requirement: `deployment/FR-218` — the pooler's lookup and provisioner roles log in with what the pooler presents

A converge SHALL leave the pooler's lookup role and the provisioner role each able to log in at the pooler's upstream address with the password the pooler presents for it, which is its secret file's value without surrounding whitespace. It SHALL set a role's password only when its login fails, and SHALL fail when the login still fails after it.

#### Scenario: a lookup or provisioner role holding another password is repaired {#deployment/FR-218/S1}
- **WHEN** a host converges whose lookup role or provisioner role holds a password other than the one the pooler presents for it
- **THEN** that role logs in at the pooler's upstream address with the presented value
- **AND** a sandbox role and the provisioner then authenticate through the pooler

#### Scenario: a host in step is left alone, and a check run only reports {#deployment/FR-218/S2}
- **WHEN** a host converges whose lookup and provisioner roles already log in with the presented values, or a host where one does not is converged with `--check`
- **THEN** the first sets no password and reports no change
- **AND** the check run reports one pending change and sets no password

#### Scenario: a role that still cannot log in fails the converge {#deployment/FR-218/S3}
- **WHEN** the lookup role or the provisioner role cannot log in with the presented value after the converge
- **THEN** the converge fails, naming the role, the address and the secret file, and prints no password
