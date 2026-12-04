## ADDED Requirements

### Requirement: `deployment/FR-342` - a cutover runs the gateway its release locks

A product release's build SHALL record the gateway release it locks. While the gateway unit is active, the before_cutover step SHALL switch the gateway to the release the release about to serve locks whenever the unit runs another one, whether or not their wire versions differ, and SHALL stop the cutover with the serving release untouched when the unit is not active after the switch. When the locked gateway release is the one running, the step SHALL restart nothing. When the locked gateway release is not built, or the release records none, the step SHALL leave a running gateway that speaks the release's wire version and stop the cutover otherwise, and SHALL say so when no gateway runs. The switch SHALL refuse a gateway that does not speak the wire of the serving release as well as of the release about to serve. When anything fails after the switch moves `current`, a failed probe included, it SHALL point `current` back at the previous gateway release, restart that one when it ran, and the cutover SHALL stop with the serving release untouched; the unit SHALL be disabled only when no previous gateway ran or it fails its probe too. A rollback SHALL run the gateway release the release it returns to locks.

#### Scenario: a release that speaks the running gateway's wire but locks another gateway {#deployment/FR-342/S1}
- **GIVEN** the gateway unit runs `0.9.0-000000000000`, speaking wire versions 2 and 1
- **AND** a release that speaks wire 2 and locks `1.2.3-abcdef123456`, which is built
- **WHEN** the before_cutover step runs
- **THEN** it names both gateway releases, switches `current` to `1.2.3-abcdef123456` and restarts the unit, and exits 0

#### Scenario: a release that locks the running gateway {#deployment/FR-342/S2}
- **GIVEN** a release that locks `0.9.0-000000000000`, the gateway release the unit runs
- **WHEN** the before_cutover step runs
- **THEN** it says nothing is restarted and calls no restart

#### Scenario: the build records the locked gateway {#deployment/FR-342/S3}
- **GIVEN** a build checkout that locks ex_sandbox `1.10.0` at `56441aff58cf`
- **WHEN** the after_build step runs
- **THEN** the release's `GATEWAY_ID` reads `1.10.0-56441aff58cf`
- **AND** a release without ex_sandbox records none

#### Scenario: a locked gateway that is not built {#deployment/FR-342/S4}
- **GIVEN** a release that locks a gateway release the gateway root does not hold, and speaks a wire version the running gateway speaks
- **WHEN** the before_cutover step runs
- **THEN** it names the missing gateway release, restarts nothing and exits 0

#### Scenario: a rollback runs its own gateway {#deployment/FR-342/S5}
- **GIVEN** the gateway unit runs `1.2.3-abcdef123456`
- **AND** the release a rollback returns to locks `0.9.0-000000000000`, which is built
- **WHEN** the before_cutover step runs
- **THEN** it switches `current` to `0.9.0-000000000000`, restarts the unit and exits 0

#### Scenario: a failed switch leaves the serving release untouched {#deployment/FR-342/S6}
- **GIVEN** a release that locks another gateway release than the one the unit runs
- **WHEN** the unit's restart fails after `current` has moved
- **THEN** `current` names the previous gateway release again and the unit is restarted on it
- **AND** the step exits nonzero saying the cutover stops and the serving release is untouched

#### Scenario: a new gateway that fails its probe is not kept {#deployment/FR-342/S7}
- **GIVEN** the gateway unit runs `0.9.0-000000000000`
- **AND** the locked gateway release `1.2.3-abcdef123456` fails its probe after the switch
- **WHEN** the before_cutover step runs
- **THEN** `current` names `0.9.0-000000000000` again, the unit is restarted on it and probed, and the step exits nonzero saying `switch refused: new gateway failed its probe; previous gateway restored`
- **AND** when `0.9.0-000000000000` fails its probe too, the unit is stopped and disabled and the deploy records `degraded`

### Requirement: `deployment/FR-343` - the status names the gateway release that runs

When the hosting manifest names the gateway root, `lagrange-status`'s `gateway` item for an active unit SHALL name the gateway release `current` points at, and SHALL fail naming it, the release the serving release locks, and `mix host.gateway` when the two differ. A serving release that records no locked gateway, or an empty gateway root, SHALL leave the item `ok`. While a deploy holds the deploy lock, a difference SHALL warn, saying a deploy is in progress, instead of failing.

#### Scenario: the serving release locks another gateway {#deployment/FR-343/S1}
- **GIVEN** an active gateway unit whose `current` names `1.12.2-732afe772cea`
- **WHEN** the serving release locks `1.12.3-0d155f54cae9`, then `1.12.2-732afe772cea`
- **THEN** the item fails naming both and `mix host.gateway`, then is ok naming `runs 1.12.2-732afe772cea`

#### Scenario: a deploy is switching the gateway {#deployment/FR-343/S2}
- **GIVEN** an active gateway unit whose `current` names another release than the serving release locks
- **WHEN** a deploy holds the deploy lock
- **THEN** the item warns naming both and `deploy in progress`, and the reader exits 0

### Requirement: `deployment/FR-344` - lost sandboxes come back in batches

Boot recovery SHALL mark every sandbox whose compute it finds lost `starting` before it queues any start, and SHALL queue the owed starts in batches of a configured size, 3 by default, queuing each batch after every sandbox of the previous one has left `starting` or a configured timeout, 120 s by default, has passed. A start that fails to queue SHALL go out again with the next batch; one still not queued at the end, or when waiting on a batch fails, SHALL be marked `failed` for the host-failure relaunch and named in the log, so no row stays `starting` without a queued start. One pass SHALL run at a time: a gateway `hello` during a pass SHALL run one more pass after it.

#### Scenario: a batch waits for the one before it {#deployment/FR-344/S1}
- **GIVEN** three lost sandboxes and a batch size of 2
- **WHEN** boot recovery runs
- **THEN** all three read `starting` and two starts are queued
- **AND** the third is queued only after the first two have left `starting`
- **AND** a batch that never leaves `starting` holds the next one only until the timeout

#### Scenario: a start that cannot be queued {#deployment/FR-344/S2}
- **GIVEN** lost sandboxes whose first start fails to queue
- **WHEN** boot recovery runs
- **THEN** the failed start is queued with the next batch
- **AND** when no start can be queued, every row reads `failed` with `mechanism_error` and the log names each one

## MODIFIED Requirements

### Requirement: `deployment/FR-091` — the sandbox gateway has its own lifecycle

Each sandbox host SHALL run its sandbox gateway as a unit separate from
the platform release units. A platform deploy SHALL NOT restart the
gateway. A gateway upgrade SHALL be a separate operator step. The deploy
SHALL report that step when it is due, and the step SHALL report how many
sandboxes it relaunched. The gateway SHALL hold no platform secret, cookie
or database credential, and no capability in the host's initial user
namespace. The upgrade SHALL NOT switch the platform to a gateway that
cannot launch a confined sandbox: it SHALL put back and restart the
gateway that ran before and refuse the switch, and only when none ran or
that one cannot launch either SHALL the platform launch sandboxes itself
and the deploy record why.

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
- **AND** no gateway ran before it, or the one that did fails its probe too
- **WHEN** the operator runs the gateway upgrade
- **THEN** the gateway unit is stopped, its socket is gone, the deploy is recorded `degraded` with the probe's error, and the next sandbox start is launched by the platform
