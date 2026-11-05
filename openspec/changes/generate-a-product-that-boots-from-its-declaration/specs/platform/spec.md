## ADDED Requirements

### Requirement: `platform/FR-147` - a generated product passes its gates

`mix lagrange.new <name>` SHALL write a product directory with the
product declaration, one platform child, the router macros, the shell's
components, the gate preset, the host files and CI. The written product
SHALL pass `mix prepush` with no hand edit. The generator SHALL NOT
write Phoenix's `core_components.ex`.

#### Scenario: new then prepush {#platform/FR-147/S1}
- **GIVEN** an empty directory and a database server
- **WHEN** `mix lagrange.new shop` runs and then `mix prepush` runs in `shop`
- **THEN** `mix prepush` exits 0, and the product's hand-editable `lib` and `config` files hold 200 lines or fewer

#### Scenario: no second component library {#platform/FR-147/S2}
- **GIVEN** the product written in S1
- **WHEN** its `lib` is searched for `def button(` and `def input(`
- **THEN** no file defines them, and its layouts call `LagrangeWeb.Shell.CoreComponents`

### Requirement: `platform/FR-148` - the platform starts the framework's processes

Each framework process a declared extension needs SHALL be started by
the platform from that extension's children. A product's supervision
tree SHALL NOT need to name a framework process. The admin endpoint
SHALL start when the admin extension is declared and its host is
configured. The live agent feed SHALL start only when the product lists
the agent pages package.

#### Scenario: the web kit's processes {#platform/FR-148/S1}
- **GIVEN** a fixture product that declares the web kit extension and whose application children are its repo, `{Lagrange.Platform, []}` and its endpoint
- **WHEN** it starts
- **THEN** `LagrangeWeb.IdentityAnnouncement` and `LagrangeWeb.Auth.Throttle.Counter` are running under `Lagrange.Platform`

#### Scenario: the admin extension declared without a host {#platform/FR-148/S2}
- **GIVEN** the fixture product of S1 declaring the admin extension with no admin host configured
- **WHEN** it starts
- **THEN** the admin endpoint is not running, and the boot log names the missing host key once

#### Scenario: no agent pages, no feed {#platform/FR-148/S3}
- **GIVEN** the fixture product of S1 declaring the admin extension with its host configured, and not listing `lagrange_engine_admin`
- **WHEN** it starts
- **THEN** the admin endpoint is running and no agent feed process is running

### Requirement: `platform/FR-149` - wiring is stated once

The platform child SHALL read the product from `config :lagrange_kernel,
product:` and SHALL derive the product's Ash domains from its OTP
application. Oban queues SHALL be declared in the product declaration
and merged by the platform. A product child option SHALL override a
derived value only when given.

#### Scenario: the child with no options {#platform/FR-149/S1}
- **GIVEN** a fixture product with `config :lagrange_kernel, product: Shop.Product`, a declaration with `queues default: 10, mail: 5`, and `{Lagrange.Platform, []}` as its child
- **WHEN** it starts
- **THEN** Oban runs the platform's queues plus `default` at 10 and `mail` at 5, and the product's domains answer `Ash.Domain` reads

#### Scenario: a domain outside the OTP app {#platform/FR-149/S2}
- **GIVEN** the fixture of S1 whose child passes `domains: [Shop.Accounts, Other.Domain]`
- **WHEN** it starts
- **THEN** both domains are used and nothing is derived

### Requirement: `platform/FR-150` - framework migrations come from the framework

The framework's own schema changes and job renames SHALL be applied by
a migration path the framework ships. `mix ash.migrate` in a product
SHALL run that path before the product's own. A framework upgrade SHALL
NOT write a migration into a product's repository. A framework column
removal SHALL ship in two releases, the first ceasing to read and write
the column and the second dropping it, and the path SHALL refuse to
apply a drop whose first release the database has not seen.

#### Scenario: a framework migration on upgrade {#platform/FR-150/S1}
- **GIVEN** a fixture product at the previous framework pin and a framework migration added since
- **WHEN** the pin moves and `mix ash.migrate` runs
- **THEN** the framework migration is applied, and `git status` in the product shows no new migration file

#### Scenario: a drop before its first release {#platform/FR-150/S2}
- **GIVEN** a fixture database at a framework release before the one that stopped using column `c`, and a framework pin whose path holds both that release's migrations and the contraction dropping `c`
- **WHEN** `mix ash.migrate` runs
- **THEN** it refuses the contraction, names the release to deploy first, and `c` still exists
