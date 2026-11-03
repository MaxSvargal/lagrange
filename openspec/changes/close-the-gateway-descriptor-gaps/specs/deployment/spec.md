## ADDED Requirements

### Requirement: `deployment/FR-214` — the sandbox gateway's descriptors do not grow with what it forwards

The sandbox gateway SHALL close each descriptor it adopts for a forward when that forward ends, however it ends. A listener or the egress resolver that fails for want of a descriptor SHALL back off and resume, and SHALL NOT stop the gateway or retry without a pause.

#### Scenario: a forward that ends returns its descriptor {#deployment/FR-214/S1}
- **WHEN** the gateway forwards a connection and the connection closes
- **THEN** the gateway's open descriptor count returns to its value before the forward

#### Scenario: a forward killed mid-way returns its descriptor {#deployment/FR-214/S2}
- **GIVEN** a forward in progress
- **WHEN** the process handling it, or the acceptor that adopted its socket, is killed
- **THEN** the adopted descriptor is closed, and the gateway's open descriptor count returns to its value before the forward

#### Scenario: an accept at the limit backs off {#deployment/FR-214/S3}
- **GIVEN** a gateway with no descriptor free
- **WHEN** a connection arrives for a forward
- **THEN** the listener waits before it accepts again, keeps running, and accepts the next connection once a descriptor is free

#### Scenario: the resolver at the limit backs off {#deployment/FR-214/S4}
- **GIVEN** a gateway with no descriptor free
- **WHEN** a sandbox sends a name query
- **THEN** the resolver waits before it reads again, keeps running, and answers the next query once a descriptor is free

#### Scenario: the count stays flat on the host {#deployment/FR-214/S5}
- **GIVEN** a host whose gateway restarted on the release that carries this requirement
- **WHEN** it forwards for an hour
- **THEN** its open descriptor count at the end of the hour exceeds the count at the start by no more than the forwards open at the end

### Requirement: `deployment/FR-215` — every ruleset the platform ships accepts loopback first

Each nftables ruleset a Lagrange role installs SHALL accept loopback traffic in its input chain ahead of the conntrack rules, so that an idle loopback connection's FIN is never dropped as invalid.

#### Scenario: the product ruleset {#deployment/FR-215/S1}
- **WHEN** the firewall role's ruleset is rendered
- **THEN** its input chain accepts `iif lo` before `ct state established,related accept` and before `ct state invalid drop`

#### Scenario: the gateway host's ruleset {#deployment/FR-215/S2}
- **WHEN** the gateway role's ruleset is read
- **THEN** its input chain accepts `iif lo` before `ct state established,related accept` and before `ct state invalid drop`

### Requirement: `deployment/FR-216` — a release slot runs with room for its connections

Each release slot unit SHALL run with a soft descriptor limit of 65536.

#### Scenario: the unit carries the limit {#deployment/FR-216/S1}
- **WHEN** the platform role renders the release slot unit
- **THEN** its service section sets `LimitNOFILE=65536`

#### Scenario: a running slot has the limit {#deployment/FR-216/S2}
- **GIVEN** a converged host with a release slot running
- **WHEN** the slot's main process limits are read
- **THEN** its soft and hard open-file limits are both 65536

### Requirement: `deployment/FR-217` — a converge clears epmd names whose node is gone

A converge SHALL remove each registration in the product's epmd whose node is not running, and SHALL keep the registration of each running node. It SHALL report a removal as a change, and a converge with nothing to remove as unchanged.

#### Scenario: a stale name is removed {#deployment/FR-217/S1}
- **GIVEN** the product's epmd holds a name for a release slot whose node has exited
- **WHEN** a converge runs
- **THEN** epmd no longer lists that name, the task reports a change, and the slot's next start registers its name

#### Scenario: a running node keeps its name {#deployment/FR-217/S2}
- **GIVEN** a release slot serving, with its name registered
- **WHEN** a converge runs
- **THEN** epmd still lists that name with the same port, and the slot's node connections are not dropped

#### Scenario: nothing stale {#deployment/FR-217/S3}
- **GIVEN** every name in the product's epmd belongs to a running node
- **WHEN** a converge runs
- **THEN** the task reports unchanged
