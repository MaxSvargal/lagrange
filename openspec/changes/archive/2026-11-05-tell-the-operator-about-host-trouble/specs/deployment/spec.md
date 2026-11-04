## ADDED Requirements

### Requirement: `deployment/FR-219` — the host status and the probe name the gateway's state and a missing status reader

`lagrange-status` SHALL print a `gateway` item naming the state of the
unit `lagrange_gateway_unit` names, failing when that unit is not active
or not installed, and `mix host.status` and `mix host.probe` SHALL report
it with the unit's logs as the next step. When the host has no
`lagrange-status`, both tasks SHALL report one failing `lagrange-status`
item that names the reader's path and sends the operator to
`mix host.converge`. A product without hosting SHALL get no gateway item.

#### Scenario: the gateway's state is named, and a down gateway fails {#deployment/FR-219/S1}

- **WHEN** the gateway unit is active, then failed
- **THEN** the reader's `gateway` item is ok naming `active`, then fails naming `failed`
- **AND** `mix host.status` reports the failing item with `mix host.logs` of the unit as its next step

#### Scenario: host.status names a missing lagrange-status {#deployment/FR-219/S2}

- **WHEN** the host answers that `/usr/local/bin/lagrange-status` is not found
- **THEN** `mix host.status` reports a failing `lagrange-status` item naming that path
- **AND** its next step is `mix host.converge`

#### Scenario: host.probe reports the gateway and a missing lagrange-status {#deployment/FR-219/S3}

- **WHEN** the probe runs on a host whose gateway is down, then on one without `lagrange-status`
- **THEN** the probe reports the failing `gateway` item after the sandbox launch
- **AND** on the second host it reports the failing `lagrange-status` item instead

#### Scenario: only a product with hosting names a gateway unit {#deployment/FR-219/S4}

- **WHEN** the host playbook is derived with and without the hosting extension
- **THEN** only the first sets `lagrange_gateway_unit` to `ex-sandbox-gateway.service`

### Requirement: `deployment/FR-220` — the descriptor reader and the host alert count each release slot

`<product>-descriptors` SHALL count, beside the units an extension names,
each of the product's release slot units, `<product>@<slot>.service`,
while it is active. A slot at or above 80% of its soft open-files limit
SHALL fail `mix host.probe`, and the host alert SHALL warn at 50% and turn
critical at 80% for it as it does for an extension's unit.

#### Scenario: the reader counts each release slot {#deployment/FR-220/S1}

- **WHEN** the reader rendered for product `shop` with slots `a` and `b` runs while `shop@a.service` holds 85 of its 100 descriptors and `shop@b.service` is inactive
- **THEN** it fails `descriptors:shop@a.service` naming 85 of 100, reports the extension's unit and leaves out the inactive slot
- **AND** its record for the alert holds `shop@a.service`

#### Scenario: the alert goes critical for a release slot {#deployment/FR-220/S2}

- **WHEN** the record holds a release slot above 80% of its limit for two checks
- **THEN** the host alert sends one critical message naming the slot's unit and its counts
