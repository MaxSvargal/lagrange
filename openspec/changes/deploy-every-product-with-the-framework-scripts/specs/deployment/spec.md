## ADDED Requirements

### Requirement: `deployment/FR-266` — a gateway switch takes effect or fails

The gateway switch SHALL point the gateway's `current` link at the locked release, replacing the link itself, and SHALL fail without restarting the gateway when `current` does not resolve to the locked release afterwards. Its success line SHALL name the release `current` resolves to.

#### Scenario: current already points at an older release {#deployment/FR-266/S1}
- **GIVEN** a gateway root whose `current` is a link to the directory `1.10.0-aaaa`, and a locked release `1.12.1-bbbb`
- **WHEN** the switch runs
- **THEN** `current` resolves to `1.12.1-bbbb`, and `1.10.0-aaaa` holds no `current.new`

#### Scenario: a link that does not move {#deployment/FR-266/S2}
- **GIVEN** a gateway root where replacing `current` leaves it on the old release
- **WHEN** the switch runs
- **THEN** it exits non-zero, names both releases, and does not restart the gateway unit

### Requirement: `deployment/FR-267` — a product deploys with no host script of its own

A product that ships no `ops/host` scripts SHALL deploy, roll back, switch its gateway and run its host graders through the framework's tasks. Before anything is built, a push deploy SHALL converge the roles the product's manifests tag `runtime`, or the tags the product's `push_tags` names when it names any, from the commit being deployed. A failed converge SHALL stop the deploy before anything is built.

#### Scenario: a product with no host scripts {#deployment/FR-267/S1}
- **GIVEN** a product checkout with no `ops/host` directory
- **WHEN** the operator runs `mix host.deploy`, `mix host.gateway`, `mix host.rollback` and `mix host.graders`
- **THEN** each runs the framework's script for that product

#### Scenario: the runtime roles converge before the build {#deployment/FR-267/S2}
- **GIVEN** a product whose host declaration names no `push_tags`
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the roles tagged `runtime` converge on that host before the build, and a converge that fails stops the deploy with the serving release untouched

#### Scenario: a product overrides the tags {#deployment/FR-267/S3}
- **GIVEN** a product whose host declaration names `push_tags: ~w(browser toolchain)`
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the converge runs with `browser,toolchain` and not `runtime`

### Requirement: `deployment/FR-268` — a deploy upgrades a gateway its release needs

lagrange_hosting SHALL declare a `before_cutover` deploy step (`deployment/FR-273`) that compares the wire versions of the release about to serve and the running gateway. When they share none, it SHALL switch the gateway to the locked release (`deployment/FR-266`) and fail unless the gateway serves afterwards. When they share one, it SHALL restart nothing.

#### Scenario: the new release needs a newer gateway {#deployment/FR-268/S1}
- **GIVEN** a running gateway that speaks wire 2 and 1, and a release that speaks only 3
- **WHEN** the deploy runs
- **THEN** the gateway is switched and probed before the cutover, and the release is served

#### Scenario: the gateway switch fails {#deployment/FR-268/S2}
- **GIVEN** a release that needs a newer gateway whose probe sandbox does not start
- **WHEN** the deploy runs
- **THEN** it stops before the cutover, and the previous release still serves

### Requirement: `deployment/FR-269` — every script a host task runs is executable

Every script that a host task runs directly SHALL carry the executable bit in the package. The package's suite SHALL fail when one does not.

#### Scenario: a script loses its executable bit {#deployment/FR-269/S1}
- **GIVEN** `gateway-switch.sh` committed with mode 100644
- **WHEN** the package's suite runs
- **THEN** a test fails naming the script

### Requirement: `deployment/FR-270` — a declared guest product passes the converge guard

The converge guard SHALL count a product the inventory declares as a guest as listed, and SHALL stop on a product the inventory neither lists, declares as a guest, nor removes.

#### Scenario: a guest product on the host {#deployment/FR-270/S1}
- **GIVEN** a host with `/opt/reelsberry` marked as a product, and an inventory that declares `reelsberry` under `lagrange_host_guests`
- **WHEN** the platform role converges
- **THEN** the guard passes

#### Scenario: an undeclared product on the host {#deployment/FR-270/S2}
- **GIVEN** the same host and an inventory that does not name `reelsberry`
- **WHEN** the platform role converges
- **THEN** the guard stops the converge and names `reelsberry`

### Requirement: `deployment/FR-271` — the tenant connection budget covers the sandbox ceiling

The converge SHALL refuse a budget where the host's sandbox ceiling, times the server connections each sandbox database's pool may hold, plus the reserved connections, exceeds the tenants cluster's `max_connections`. The refusal SHALL name the three numbers and the largest pool size that fits.

#### Scenario: a budget the sandboxes can overrun {#deployment/FR-271/S1}
- **GIVEN** a sandbox ceiling of 64, a per-sandbox pool of 5, 10 reserved connections and a tenants `max_connections` of 180
- **WHEN** the databases role converges
- **THEN** it refuses and names 64, 5, 10, 180 and a fitting pool size of 2

#### Scenario: a budget that fits {#deployment/FR-271/S2}
- **GIVEN** a sandbox ceiling of 64, a per-sandbox pool of 2, 10 reserved connections and a tenants `max_connections` of 180
- **WHEN** the databases role converges
- **THEN** the preflight passes

### Requirement: `deployment/FR-272` — the health check does not collide with the serving node

The cutover's health check SHALL reach the serving release from a node that takes no listen port the serving release holds.

#### Scenario: a serving release with a fixed distribution port {#deployment/FR-272/S1}
- **GIVEN** a serving release that listens on a fixed distribution port
- **WHEN** the health check runs
- **THEN** it reports the release's answer, not `eaddrinuse`

### Requirement: `deployment/FR-273` — an extension declares a step a deploy runs before the cutover

A package's or product's roles manifest MAY name `before_cutover` deploy steps. A deploy, and a rollback, SHALL run every declared step after the build and before the serving release changes, as root under the deploy lock it holds, in manifest order (kernel, registered extensions, libraries, product), each told the product and the release about to serve. A step that exits non-zero SHALL stop the deploy before the cutover with the serving release untouched. `deploy.sh` SHALL name no package's step.

#### Scenario: a declared step runs before the cutover {#deployment/FR-273/S1}
- **GIVEN** a registered extension whose manifest names a `before_cutover` step
- **WHEN** the operator runs `mix host.deploy`
- **THEN** the step runs after the build and before the activate, with the release directory it is about to serve

#### Scenario: a failing step stops the deploy {#deployment/FR-273/S2}
- **GIVEN** a declared `before_cutover` step that exits 1
- **WHEN** the deploy runs
- **THEN** it stops naming the step, and the activate does not run

#### Scenario: a step takes the lock the deploy holds {#deployment/FR-273/S3}
- **GIVEN** a deploy holding the lock for its commit
- **WHEN** a step runs a script that takes the deploy lock
- **THEN** that script proceeds under the held lock, and the same script run outside a deploy while one holds the lock is refused
