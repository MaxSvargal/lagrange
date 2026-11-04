## MODIFIED Requirements

### Requirement: `deployment/FR-006` — the host's capabilities are read from the running kernel, never assumed by the installer

Provisioning MUST verify each kernel facility it arranged by probing for it
afterwards, and MUST refuse to report a provisioned host when a probe fails.
Re-running MUST change nothing. The units and fstab lines provisioning
writes MUST load without a systemd warning.

The facilities are cgroup v2 delegation, unprivileged user namespaces, and a
lingering session for `systemd-run --user`. `ExSandbox.Mechanism.Beam` asks the
kernel for all three and refuses to run rather than confining partially — which
means a half-provisioned host produces a platform that starts, serves Studio,
accepts a build, and refuses every sandbox. The installer is the only component
positioned to catch that, because it is the only one that knows what it just
tried to do.

Evidence: [2026-10-23-run-ci-through-the-gates](../../changes/archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

#### Scenario: a host that cannot confine is not a provisioned host {#deployment/FR-006/S1}

- **WHEN** provisioning completes on a host where any of cgroup v2 delegation,
  unprivileged user namespaces, or the lingering user session is unavailable
- **THEN** it reports failure naming the facility
- **AND** it MUST NOT leave the platform's serving unit enabled

#### Scenario: provisioning twice leaves the same host {#deployment/FR-006/S2}

- **WHEN** the provisioning run is executed a second time against a host it
  already provisioned
- **THEN** it makes no change and reports success

#### Scenario: systemd reloads a provisioned host without a warning {#deployment/FR-006/S3}

- **WHEN** systemd reloads its units on a host provisioning converged,
  including one an earlier provisioning run left
- **THEN** no slice the run wrote asks for delegation, and no storage image's
  fstab line asks for a filesystem check
- **AND** a second run changes nothing
