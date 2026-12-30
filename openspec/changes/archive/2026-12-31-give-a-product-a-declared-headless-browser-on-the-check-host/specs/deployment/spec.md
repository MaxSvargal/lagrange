## ADDED Requirements

### Requirement: `deployment/FR-1609` - a repository row declares a pinned headless browser

A repository row MAY carry `headless_browser` with `source: chrome_for_testing`, `version`, `sha256` and `command` (default `chrome`). On a host serving the row, the role SHALL download the linux64 archive of that version, SHALL verify its sha256 before unpacking, SHALL unpack it into a directory named by the version and SHALL point `command` on the accounts' PATH at its `chrome` last. A hash mismatch SHALL fail the converge naming the expected and actual hashes, and SHALL leave the previously linked browser in place. A row without the key SHALL render no browser task.

#### Scenario: a pinned archive installs {#deployment/FR-1609/S1}
- **GIVEN** a row with a version and the sha256 of a fixture archive
- **WHEN** the role renders and runs against the fixture
- **THEN** the archive is unpacked under the versioned directory and `chrome` links to it

#### Scenario: a hash mismatch installs nothing {#deployment/FR-1609/S2}
- **GIVEN** a row whose sha256 differs from the archive
- **WHEN** the role runs
- **THEN** the converge fails naming both hashes and the earlier link is unchanged

#### Scenario: no key renders no task {#deployment/FR-1609/S3}
- **GIVEN** rows without `headless_browser`
- **WHEN** the role renders
- **THEN** no browser download task is rendered

### Requirement: `deployment/FR-1610` - the converge starts the declared browser as each account

The role SHALL load an AppArmor profile that lets the unpacked browser create a user namespace and nothing else, and SHALL start `command --headless --dump-dom about:blank` as each loop account after it. A failure SHALL be a `fail` row of `mix host.probe --loop` naming the missing library or the denied profile, and the converge SHALL name the probe as its next step.

#### Scenario: a working browser passes the probe {#deployment/FR-1610/S1}
- **GIVEN** a host with the browser installed and its profile loaded
- **WHEN** the probe runs
- **THEN** the browser row is `ok`

#### Scenario: a missing library is named {#deployment/FR-1610/S2}
- **GIVEN** a browser whose start exits 127 with `libnss3.so: cannot open shared object file`
- **WHEN** the probe runs
- **THEN** the row is `fail` and names `libnss3.so`
