## ADDED Requirements

### Requirement: `verification/FR-1586` - the ceiling halt report names the TCP ports with the largest buffers and the binary memory no process holds

When the VM halts on its ceiling, the report SHALL print, after the `held binary:` line of `verification/FR-1584`, a line `unowned binary:` with the VM's binary memory less the bytes of the union of the refc binaries all processes reference (each binary once), in MB, and a line `held port:` with up to five TCP ports of the largest `buffer` option, each as owner label, buffer in KB and peer address. A port that closes during the walk SHALL be skipped; the walk SHALL read at most 200 ports and wait at most 200 ms for each.

#### Scenario: a driver buffer holder is named {#verification/FR-1586/S1}
- **GIVEN** a VM whose watchdog ceiling is its current total plus 200 MB, and a process labelled `:holder` that opens a loopback TCP socket with `buffer: 8_000_000` and reads 300 MB through it, keeping no binary
- **WHEN** the ceiling halts the VM
- **THEN** stderr has a `held port:` line whose first entry is `:holder` with a buffer of at least 7800 KB, and an `unowned binary:` line of at least 100 MB

#### Scenario: no ports prints none {#verification/FR-1586/S2}
- **GIVEN** a VM with no open TCP port that halts on its ceiling
- **WHEN** the report prints
- **THEN** the `held port:` line reads `held port: none` and the halt still exits with status 137

#### Scenario: a closing port does not stop the report {#verification/FR-1586/S3}
- **GIVEN** a port that closes between listing and reading
- **WHEN** the report prints
- **THEN** the port is skipped and the halt completes
