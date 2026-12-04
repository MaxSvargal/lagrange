## MODIFIED Requirements

### Requirement: `deployment/FR-098` — a product without hosting converges and deploys with the derived playbook

A product that registers no hosting extension SHALL converge with the
playbook derived from its declaration, with no inventory override of a
kernel role's accounts, asserts or probes. The kernel SHALL create the
product's build and cutover accounts. Checks that serve hosted apps SHALL
run only when the extension that ships them is registered. `host.deploy`
SHALL deploy a product that ships no deploy script of its own. A
rehearsal SHALL NOT share a container or port with another rehearsal.

The manifest `vars` key is an extension point (`platform/FR-265`):
contributors the packages and the product; merge `:merge` in the order of
`platform/FR-266`, and a later manifest overrides an earlier one's value
for the same variable; each contribution is validated where it is read;
tier `extension`; contract test `LagrangeTestKit.ExtensionPointCase`.

#### Scenario: a kernel-only product converges twice to no change {#deployment/FR-098/S1}

- **WHEN** the derived playbook converges a product that registers no extension, in a container
- **THEN** the converge succeeds, a second converge changes nothing
- **AND** the product's serve, build and cutover accounts exist

#### Scenario: hosting's checks follow the extension {#deployment/FR-098/S2}

- **WHEN** the playbook is derived for a product that registers hosting, and for one that does not
- **THEN** only the first one's `extensions.yml` turns on the capability check and the internal ask, and the extension requires no line of the release's env file

#### Scenario: a product without a deploy script deploys {#deployment/FR-098/S3}

- **WHEN** `host.deploy --dry-run` runs in a product with no `ops/host/deploy.sh`
- **THEN** it runs Lagrange's deploy script with `LAGRANGE_PRODUCT` set to the product

#### Scenario: two rehearsals run side by side {#deployment/FR-098/S4}

- **WHEN** two molecule runs start at once
- **THEN** each uses its own container name and ssh port
- **AND** each removes only its own container

#### Scenario: every product's objects are synced {#deployment/FR-098/S5}

- **WHEN** the backups role runs on a host with two products
- **THEN** the objects sync copies each product's assets bucket
