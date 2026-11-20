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
the hosting capability also uses, such as resolving a DNS record, gets it
from a platform service, never from hosting.

The rule is measured on the domain reference graph, like
`platform/FR-001`. It is what lets a product that hosts nothing ship
without hosting.

#### Scenario: no platform or framework node names hosting {#platform/FR-034/S1}
- **WHEN** the domain reference graph is measured
- **THEN** no L1 or L2 node has an outbound reference to `Hosting`, `Routing` or the AI gateway
- **AND** adding one fails the build with the edge named, even after the baseline is regenerated

#### Scenario: an email domain verifies without hosting {#platform/FR-034/S2}
- **WHEN** the domain reference graph is measured after email-domain claims are removed
- **THEN** a platform service that resolves DNS records reaches no `Hosting` or `Routing` module

#### Scenario: a product without the extension hosts nothing {#platform/FR-034/S3}
- **WHEN** a product that does not register the hosting extension boots
- **THEN** no hosting child, queue, schedule or route starts, and its own flows run unchanged

#### Scenario: hosting registered without a product port stops the boot {#platform/FR-034/S4}
- **WHEN** a product registers the hosting extension and names no module implementing its product port
- **THEN** the boot stops naming the hosting extension and the missing port option

### Requirement: `platform/FR-083` — a name a person or model reads comes from the product's declaration

`Lagrange.Config.product_slug/0` SHALL be `product_name/0` lowercased, keeping
letters and digits, and `lagrange` when no product is configured or the name
leaves nothing.

The DNS labels a domain owner publishes, the cookies a browser holds, and the
language fragment a model reads SHALL take the product's name or slug. A value the framework
published under the old name SHALL still be accepted where it is read: a cookie
named `_axonn_known` or `_axonn_passkey` is still read and is written back under
the new name. No DNS label is read under the old name: email-domain claims, the
one proof that read `_axonn-join`, are removed.

#### Scenario: the slug derives from the declared name {#platform/FR-083/S1}
- **WHEN** the configured product's name is `My Product 2`
- **THEN** `product_slug/0` is `myproduct2`

#### Scenario: no product leaves a neutral name {#platform/FR-083/S2}
- **WHEN** no product is configured
- **THEN** `product_slug/0` is `lagrange`

#### Scenario: a record at the old label still proves a domain {#platform/FR-083/S3}
- **WHEN** a domain publishes a token at `_axonn-join`
- **THEN** nothing reads it, and no organization admits anybody by it

#### Scenario: a browser's old cookie is read and rewritten {#platform/FR-083/S4}
- **WHEN** a request carries only the signed `_axonn_known` cookie
- **THEN** the browser counts as known and the response sets the cookie under the product's name

#### Scenario: the language fragment names the declared product {#platform/FR-083/S5}
- **WHEN** a role's output contract renders for a product named `Fixture`
- **THEN** the prompt says the reader reads `Fixture`, and names no other product
