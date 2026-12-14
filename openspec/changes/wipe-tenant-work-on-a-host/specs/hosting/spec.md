## ADDED Requirements

### Requirement: `hosting/FR-1960` - one command wipes a host's tenant work

`mix lagrange.hosting.wipe` SHALL count every sandbox, workspace and store
snapshot on the host and SHALL change nothing unless it is given `--yes`.
With `--yes` it SHALL remove each through its existing destroy path:
`Lagrange.Hosting.Destroy.destroy_sandbox/2`, `Lagrange.Storage.Backend`
for workspace directories followed by their home rows, and the snapshot
retention step. A failed item SHALL be logged with its id and reason, SHALL
be listed in the report, and SHALL NOT stop the other items. A rerun SHALL
find only what an earlier run could not remove. Accounts, organizations,
subscriptions, payments and invoices SHALL NOT be touched.

#### Scenario: a dry run counts and changes nothing {#hosting/FR-1960/S1}
- **GIVEN** a host with a homed workspace, a workspace with no home and a completed store snapshot
- **WHEN** the wipe runs without `yes`
- **THEN** it reports two workspaces and one snapshot, and both directories, the home row, the snapshot file and its `completed` row are unchanged

#### Scenario: yes removes through the destroy paths and a rerun finds none {#hosting/FR-1960/S2}
- **GIVEN** the same host
- **WHEN** the wipe runs with `yes`
- **THEN** both workspace directories and the home row are gone, the snapshot file is gone and its row is `reaped`
- **AND** a second run with `yes` finds nothing

#### Scenario: a failed item is logged and the rest are removed {#hosting/FR-1960/S3}
- **GIVEN** four items of which one is refused and one raises, and a kind whose listing fails
- **WHEN** the wipe runs with `yes`
- **THEN** the other two are removed, the report lists the two failures with their ids and reasons and the listing failure, and the log names each

### Requirement: `hosting/FR-1961` - the product wipes its projects and sites through its port

`Lagrange.Hosting.Product` SHALL offer the optional callback
`wipe_tenant_work/1`, called with the wipe's `yes:` before the platform's
kinds. Its reports SHALL lead the wipe's report. A product that does not
implement it SHALL add no report. Lagrange SHALL name no product.

#### Scenario: the port's reports come first, under the same yes {#hosting/FR-1961/S1}
- **GIVEN** a product port reporting projects and sites, and one without the callback
- **WHEN** the wipe runs without `yes`, then with `yes`
- **THEN** the port is called with `yes: false`, then `yes: true`, its reports lead the result, and the port without the callback adds none
