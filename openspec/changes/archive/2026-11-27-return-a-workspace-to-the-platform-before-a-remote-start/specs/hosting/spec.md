## ADDED Requirements

### Requirement: `sandbox/FR-342` — a workspace is the platform account's again before a remote start

Before a sandbox starts on a remote gateway, the platform host SHALL give the
entries of its workspace that a local start handed to the sandbox uid back to
the platform account, which the gateway acts as over NFS. A host without the
helper, or a helper that refuses, SHALL NOT stop the start: the platform logs
it and starts the sandbox. A local start SHALL keep handing the entries to the
sandbox uid.

#### Scenario: a workspace handed off locally starts remotely {#sandbox/FR-342/S1}

- **WHEN** a sandbox whose workspace entries belong to its sandbox uid is
  launched on a remote gateway
- **THEN** the platform runs the gateway role's helper on that workspace
  through `sudo -n` before the launch

#### Scenario: no helper, no change {#sandbox/FR-342/S2}

- **WHEN** the helper is absent or the sandbox has no workspace
- **THEN** the start goes on as before
