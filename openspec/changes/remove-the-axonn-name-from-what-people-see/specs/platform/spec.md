## ADDED Requirements

### Requirement: `platform/FR-083` — a name a person or model reads comes from the product's declaration

`Lagrange.Config.product_slug/0` SHALL be `product_name/0` lowercased, keeping
letters and digits, and `lagrange` when no product is configured or the name
leaves nothing.

The DNS labels a domain owner publishes, the cookies a browser holds, and the
language fragment a model reads SHALL take the product's name or slug. A value the framework
published under the old name SHALL still be accepted where it is read: a TXT
record at `_axonn-join` still proves a domain, and a cookie named `_axonn_known`
or `_axonn_passkey` is still read and is written back under the new name.

#### Scenario: the slug derives from the declared name {#platform/FR-083/S1}
- **WHEN** the configured product's name is `My Product 2`
- **THEN** `product_slug/0` is `myproduct2`

#### Scenario: no product leaves a neutral name {#platform/FR-083/S2}
- **WHEN** no product is configured
- **THEN** `product_slug/0` is `lagrange`

#### Scenario: a record at the old label still proves a domain {#platform/FR-083/S3}
- **WHEN** a domain publishes its token at `_axonn-join` and nothing at the product's label
- **THEN** the claim is verified

#### Scenario: a browser's old cookie is read and rewritten {#platform/FR-083/S4}
- **WHEN** a request carries only the signed `_axonn_known` cookie
- **THEN** the browser counts as known and the response sets the cookie under the product's name

#### Scenario: the language fragment names the declared product {#platform/FR-083/S5}
- **WHEN** a role's output contract renders for a product named `Fixture`
- **THEN** the prompt says the reader reads `Fixture`, and names no other product
