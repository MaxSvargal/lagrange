## ADDED Requirements

### Requirement: `deployment/FR-091` — the sandbox gateway has its own lifecycle

Each sandbox host SHALL run its sandbox gateway as a unit separate from
the platform release units. A platform deploy SHALL NOT restart the
gateway. A gateway upgrade SHALL be a separate operator step. The deploy
SHALL report that step when it is due, and the step SHALL report how many
sandboxes it relaunched. The gateway SHALL hold no platform secret, cookie
or database credential, and no capability in the host's initial user
namespace. The upgrade SHALL NOT switch the platform to a gateway that
cannot launch a confined sandbox; the platform SHALL keep launching
sandboxes itself and the deploy SHALL record why.

#### Scenario: a deploy leaves the gateway running {#deployment/FR-091/S1}
- **GIVEN** a host with a running gateway
- **WHEN** a platform deploy builds, installs and switches to a new release
- **THEN** the gateway unit's invocation id is unchanged

#### Scenario: a gateway upgrade relaunches and reports {#deployment/FR-091/S2}
- **GIVEN** a deploy whose ex_sandbox version differs from the running gateway's
- **WHEN** the deploy finishes, and then the operator runs the gateway upgrade
- **THEN** the deploy names the pending upgrade, and the upgrade reports the count of sandboxes relaunched, each running afterwards

#### Scenario: the gateway holds no platform secret {#deployment/FR-091/S3}
- **WHEN** the gateway unit's environment and readable files are listed on a converged host
- **THEN** none is a platform secret, an Erlang cookie of the platform or a database credential

#### Scenario: the gateway holds no host capability {#deployment/FR-091/S4}
- **WHEN** the gateway unit is read on a converged host
- **THEN** it grants no ambient or bounded capability, and its command runs under the same user-namespace wrapper as the platform release

#### Scenario: a gateway that cannot launch is not switched to {#deployment/FR-091/S5}
- **GIVEN** a gateway whose probe sandbox fails to start
- **WHEN** the operator runs the gateway upgrade
- **THEN** the gateway unit is stopped, its socket is gone, the deploy is recorded `degraded` with the probe's error, and the next sandbox start is launched by the platform

## MODIFIED Requirements

### Requirement: `deployment/FR-015` — hardening MUST NOT disable the facilities confinement is built from

The host MUST keep an active LSM, a loaded seccomp filter, `nft` on `PATH`,
and MUST permit the unprivileged user namespace `bwrap --unshare-user`
requires. The sandbox gateway's carrier (`let-sandboxes-outlive-a-deploy` D6)
replaces `pasta` and `/dev/net/tun`, which the host no longer needs. The
evidence is the sentence `ExSandbox.Hardening.tier/0` produces, which is
recorded into each sandbox's own state.

Evidence: [2026-10-23-run-ci-through-the-gates](../../../archive/2026-10-23-run-ci-through-the-gates/specs/deployment/spec.md).

#### Scenario: the tier a sandbox records names real enforcement {#deployment/FR-015/S1}

- **WHEN** a sandbox is launched on the provisioned host and its recorded state
  is read
- **THEN** the tier string names an active LSM, a seccomp mode other than `0`,
  and the network layer as enforceable

#### Scenario: the namespace permission is not host-wide {#deployment/FR-015/S2}

- **WHEN** an unprivileged process that is not `bwrap` attempts to create a
  user namespace
- **THEN** the attempt is refused
- **AND** `bwrap --unshare-user` still succeeds
