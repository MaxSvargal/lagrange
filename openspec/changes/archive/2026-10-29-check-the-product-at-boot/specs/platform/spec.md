## ADDED Requirements

### Requirement: `platform/FR-068` — the product is checked at boot

A release SHALL refuse to boot when `config :lagrange_platform, product:` is
unset or names a module that is not a product declaration, with a message
that names the key and the file to set it in. The same boot SHALL run every
registered boot check over the loaded declaration and report all failures in
one message.

#### Scenario: no product, no boot {#platform/FR-068/S1}
- **WHEN** a release starts with no `product:` configured
- **THEN** the boot stops before any child starts
- **AND** the message names `config :lagrange_platform, product:` and `config/config.exs`

#### Scenario: a declared product boots {#platform/FR-068/S2}
- **WHEN** a release starts with `product:` naming a module that uses `Lagrange.Product`
- **THEN** it boots, and the first mail, charge and inbound webhook read that declaration

#### Scenario: every failing check is reported at once {#platform/FR-068/S3}
- **WHEN** two boot checks fail
- **THEN** the boot message lists both

#### Scenario: `product:` names a module that is not a declaration {#platform/FR-068/S4}
- **WHEN** `product:` names a module that does not exist or does not use `Lagrange.Product`
- **THEN** the boot stops before any child starts
- **AND** the message names the module and says it is not a product declaration

#### Scenario: a product that still starts its own guard boots {#platform/FR-068/S5}
- **WHEN** a product's own child list also contains `Lagrange.Storage.Repository.Guard`, as axonn's does before its pin bump
- **THEN** the release boots with one guard running

### Requirement: `platform/FR-069` — one product name wherever a person sees one

Every product name the platform shows a person or a client (page titles,
the passkey relying-party name, the TOTP issuer, the mail sender name, the
MCP `serverInfo.name` and the admin root's `data-app`) SHALL be the declared
identity name, unless the release sets `product_name:`, which then wins
everywhere.

#### Scenario: the declared name shows {#platform/FR-069/S1}
- **WHEN** a product declares identity name "Reelsberry" and sets no `product_name:`
- **THEN** the sign-in page title, the passkey prompt, the TOTP issuer and the MCP `serverInfo.name` all read "Reelsberry"

#### Scenario: the override wins everywhere {#platform/FR-069/S2}
- **WHEN** `product_name: "Axonn"` is set and the identity name differs
- **THEN** every surface listed reads "Axonn"
