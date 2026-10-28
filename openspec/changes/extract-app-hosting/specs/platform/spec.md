## MODIFIED Requirements

### Requirement: `platform/FR-034` — hosting generated applications is a product capability

Hosting a generated application SHALL be an extension that the product
which generates applications registers. It SHALL NOT be a platform service.
A product that does not register it SHALL start none of its children,
queues, schedules or routes. The extension covers:

- environments, deployments and BEAM sandboxes;
- the per-application data store and payment connection;
- custom domains, the edge proxy and its certificate gate;
- the AI gateway that generated applications call.

No platform service and no framework module SHALL name a module of it. The
extension SHALL reach the product that generates applications only through
its product port.

The platform keeps what any product needs to sell to and serve its
customers: accounts, tenancy, billing, metering, storage and assets,
notifications, inbound and outbound webhooks, operators, passkeys,
verification and observability. A platform service that needs a mechanism
the hosting capability also uses, such as resolving a DNS TXT record to
verify an email domain, gets it from a platform service, never from hosting.

The rule is measured on the domain reference graph, like
`platform/FR-001`. It is what lets a product that hosts nothing ship
without hosting.

#### Scenario: no platform or framework node names hosting {#platform/FR-034/S1}
- **WHEN** the domain reference graph is measured
- **THEN** no L1 or L2 node has an outbound reference to `Hosting`, `Routing` or the AI gateway
- **AND** adding one fails the build with the edge named, even after the baseline is regenerated

#### Scenario: an email domain verifies without hosting {#platform/FR-034/S2}
- **WHEN** a person verifies their organization's email domain by a DNS TXT record
- **THEN** the record is resolved by a platform service
- **AND** the verification succeeds and fails exactly as it did before, with the same message

#### Scenario: a product without the extension hosts nothing {#platform/FR-034/S3}
- **WHEN** a product that does not register the hosting extension boots
- **THEN** no hosting child, queue, schedule or route starts, and its own flows run unchanged

#### Scenario: hosting registered without a product port stops the boot {#platform/FR-034/S4}
- **WHEN** a product registers the hosting extension and names no module implementing its product port
- **THEN** the boot stops naming the hosting extension and the missing port option
