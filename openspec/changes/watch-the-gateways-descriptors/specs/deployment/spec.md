## ADDED Requirements

### Requirement: `deployment/FR-213` — a unit's descriptor headroom is watched

The host SHALL count the open descriptors of the main process of each active unit an extension names against that process's soft open-files limit, and report counts only, never an environment or a file's contents. `mix host.probe` SHALL fail when a unit holds 80% of its limit or more and name the unit's logs as the next step. The host alert SHALL warn at 50% and turn critical at 80%. Hosting SHALL name its sandbox gateway, and a product without hosting SHALL name none.

#### Scenario: a unit near its limit fails the probe {#deployment/FR-213/S1}
- **WHEN** `mix host.probe` runs and an active named unit holds 80% or more of its soft limit
- **THEN** it prints `fail descriptors:<unit>` with the open count, the limit and the percentage, and fails naming `mix host.logs <unit>`

#### Scenario: headroom passes and an inactive unit is not counted {#deployment/FR-213/S2}
- **WHEN** the reader runs with one named unit below 80% and another inactive
- **THEN** it prints one `ok` line for the first, none for the second, and exits 0, and its record holds the same counts

#### Scenario: only hosting names the gateway {#deployment/FR-213/S3}
- **WHEN** the playbook is derived for a product that registers hosting, and for one that does not
- **THEN** only the first one's `extensions.yml` sets `lagrange_descriptor_units`, to `ex-sandbox-gateway.service`

#### Scenario: the alert warns before the probe fails {#deployment/FR-213/S4}
- **WHEN** a named unit's count climbs past half its limit, then past 80%, then falls back
- **THEN** the alert sends one warning, one critical escalation and one resolution, and ignores a record older than three minutes
