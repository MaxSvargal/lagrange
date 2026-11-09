## ADDED Requirements

### Requirement: `sandbox/FR-306` - a browser run killed with exit 137 says what the host saw

When a command run in the browser sandbox exits with status 137,
`BrowserSandbox.exec` SHALL return `{:error, {command, 137, text}}`
where `text` is the command's stderr followed by one line that names
the sandbox container's state and Docker's `OOMKilled` flag, or that the
container is gone, or that there is no container, and the host's load
average. Reading these SHALL NOT change the error returned and SHALL
NOT raise. For any other status, `text` SHALL be the stderr alone and
nothing SHALL be inspected.

#### Scenario: a container stopped mid-run is named {#sandbox/FR-306/S1}
- **GIVEN** a Docker browser sandbox running `sleep 30`
- **WHEN** its container is killed from outside the run
- **THEN** `exec` returns status 137 and the text's last line names the container `exited`, `OOMKilled false` and three load numbers

#### Scenario: a container that is gone is said to be gone {#sandbox/FR-306/S2}
- **GIVEN** a run that exits 137 and an inspect stand-in that answers "Error: no such object: <id>"
- **WHEN** `exec` returns
- **THEN** the text's last line says `container gone` and carries the load average

#### Scenario: any other status inspects nothing {#sandbox/FR-306/S3}
- **GIVEN** a run that exits 1 with stderr "boom"
- **WHEN** `exec` returns
- **THEN** the text is "boom" and the inspect stand-in records no call

#### Scenario: an unreadable host still returns the error {#sandbox/FR-306/S4}
- **GIVEN** a run that exits 137, an inspect stand-in that fails with "permission denied", and no readable load source
- **WHEN** `exec` returns
- **THEN** it returns status 137 and the last line says `container unknown: permission denied` and `host load unknown`
