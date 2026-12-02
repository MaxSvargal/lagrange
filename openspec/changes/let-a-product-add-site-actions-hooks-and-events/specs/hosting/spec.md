## ADDED Requirements

### Requirement: `routing/FR-067` - a site action runs with the project's own connection and handles

The platform SHALL run a contributed site action by name with the
tenant's handles and the default connection of the project's
organization for the action's direction, and SHALL record the exchange
with its secrets masked. An action SHALL NOT receive another
organization's connection.

#### Scenario: an action runs with the owner's connection {#routing/FR-067/S1}
- **GIVEN** project A whose organization has a default `:crm` connection, and a contributed action `crm.add_contact`
- **WHEN** A's handler runs `crm.add_contact` with a name and an email
- **THEN** the action receives A's connection and handles, and the exchange log has one entry with the secret masked

#### Scenario: a project with no connection gets no other's {#routing/FR-067/S2}
- **GIVEN** project B whose organization has no `:crm` connection, and A's of S1
- **WHEN** B's handler runs `crm.add_contact`
- **THEN** the result is `{:error, :not_connected}` and A's connection is not read

### Requirement: `routing/FR-068` - an inbound hook is handled only after it is verified

A call to `/_site/hooks/<receiver>` on a tenant hostname SHALL reach the
contributed receiver's verification first. Only a verified call SHALL
reach its handling, with the tenant's handles; any other SHALL answer
401.

#### Scenario: a verified hook is handled {#routing/FR-068/S1}
- **GIVEN** a receiver `pay` whose verification checks a signature
- **WHEN** a correctly signed call reaches `a.example.test/_site/hooks/pay`
- **THEN** its handling runs once with A's handles and the answer is 200

#### Scenario: a forged body is never handled {#routing/FR-068/S2}
- **WHEN** a call with a wrong signature, or one whose verification raises, reaches the same path
- **THEN** the answer is 401 and the handling is not called

### Requirement: `routing/FR-069` - each site event reaches every sink of its kind, each retried apart

The platform SHALL deliver each event a site emits to every contributed
sink of its kind, as one job per sink in the environment's store, retry
a failed delivery with backoff, and record each delivery's outcome.

#### Scenario: an event reaches two sinks {#routing/FR-069/S1}
- **GIVEN** two sinks of kind `order.created`
- **WHEN** a site emits one `order.created`
- **THEN** each sink receives it once, and two outcome rows read `delivered`

#### Scenario: one failing sink does not hold the other {#routing/FR-069/S2}
- **GIVEN** the sinks of S1, the first failing
- **WHEN** the event is emitted
- **THEN** the second's row reads `delivered`, and the first's reads `retrying` with its attempt count

### Requirement: `routing/FR-070` - each site extension point has a version, a contract suite and its contributions' own supervision

Site actions, hooks and event sinks SHALL each declare `version/0`. The
platform SHALL serve the current and the previous version of each
point, and a contribution on another SHALL fail the boot check naming
both. Each point SHALL ship a contract suite a product runs over its
contributions. Each contribution's processes SHALL run under its
extension's own supervisor.

#### Scenario: an out-of-window contribution is named at boot {#routing/FR-070/S1}
- **GIVEN** the sink point at version 2 and a sink whose `version/0` is 0
- **WHEN** the platform boots
- **THEN** the boot check fails naming the sink, version 0 and the served versions 1 and 2

#### Scenario: the hook suite fails a receiver that trusts its body {#routing/FR-070/S2}
- **WHEN** the hook suite runs over a receiver whose verification always returns `{:ok, event}`
- **THEN** its forged-body case fails

#### Scenario: a crashing sink restarts alone {#routing/FR-070/S3}
- **GIVEN** sinks of two extensions delivering under load
- **WHEN** the first extension's sink crashes five times in one second
- **THEN** only that extension's supervisor restarts, and the second's deliveries continue with none lost
