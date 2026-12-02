## ADDED Requirements

### Requirement: `platform/FR-264` - a product extends the platform at a declared point and never copies or patches it

When a product needs behaviour a platform package almost has, the fix SHALL be a platform extension point that the product contributes to, never a product copy of platform code and never a patch of it. The product's gate SHALL report as a finding:

- a product module that re-implements a public or extension module (`platform/FR-060`) of a package the product depends on: it holds at least three public functions and at least half of the platform module's public functions by name and arity, or at least half of its function bodies by a normalized fingerprint that ignores variable names, aliases and layout;
- a product module defined under a namespace a platform package owns;
- a product file that replaces a platform file it does not own: a copied hook, mix task, template or role under the same relative path.

A finding SHALL name the product module or file, the platform module or file it copies, and the command that lists the extension points (`platform/FR-268`). A product module that calls the platform module, or contributes to one of its points, SHALL NOT be a finding. A known copy SHALL pass only as an exemption row with a reason, an owner, an end date and the follow-up change or task that removes it; a row past its end date, a row whose copy is gone, and a new row the base does not hold SHALL fail.

#### Scenario: a copied platform module is a finding {#platform/FR-264/S1}
- **GIVEN** a fixture product whose `Fixture.Approve` holds the public functions of `Gatehouse.OpenSpec.Approve` with the same bodies under other variable names
- **WHEN** the product's gate runs
- **THEN** it fails with one finding naming `Fixture.Approve`, `Gatehouse.OpenSpec.Approve` and `mix gatehouse.tier --points`

#### Scenario: a module under a platform namespace is a finding {#platform/FR-264/S2}
- **WHEN** a fixture product defines `Lagrange.Extension.Patched` in its own `lib`
- **THEN** the gate fails naming the file and the namespace `Lagrange.Extension`

#### Scenario: a contribution is not a copy {#platform/FR-264/S3}
- **WHEN** a fixture product's module implements `Lagrange.Extension` and calls `Gatehouse.OpenSpec.Approve.run/2`
- **THEN** the gate reports no finding for it

#### Scenario: a known copy passes until its end date {#platform/FR-264/S4}
- **GIVEN** an exemption row for `Fixture.Approve` with a reason, an owner, the end date 2026-12-01 and the follow-up `let-a-product-approve-through-the-platform-task`
- **WHEN** the gate runs on 2026-11-20 and again on 2026-12-02
- **THEN** the first run passes and the second fails naming the row and its follow-up

#### Scenario: a new copy cannot be exempted on the branch that adds it {#platform/FR-264/S5}
- **WHEN** a branch adds a copied module and an exemption row for it that the base does not hold
- **THEN** the gate fails naming the row and saying to add an extension point instead

### Requirement: `platform/FR-265` - every extension point is declared in code and in one spec requirement

An extension point SHALL be a callback, a DSL section or option, a settings key or a manifest key whose callback or reading function carries `extension_point:` doc metadata with:

- `id`: the spec requirement that states the point;
- `contributors`: one or more of `:product`, `:package` (a registered extension) and `:host` (the host inventory);
- `merge`: `:append`, `:merge` or `:single` (`platform/FR-266`);
- `tier`: `:public` or `:extension` (`platform/FR-060`), and never `:internal`;
- `contract_test`: the test-kit module a contributor runs (`platform/FR-267`);
- `since`: the extension contract version that added it (`platform/FR-269`).

The requirement the `id` names SHALL state who contributes, the merge, the validation and its refusal, the tier and the contract test. The declaration check SHALL fail, naming the point and the field, when a field is missing or unknown, when `id` names no requirement in the living specs or an open change, when `contract_test` names no module, or when the point's module is internal.

#### Scenario: a point with no contract test is refused {#platform/FR-265/S1}
- **WHEN** a fixture package's callback carries `extension_point:` metadata without `contract_test`
- **THEN** the check fails naming the callback and `contract_test`

#### Scenario: a point citing an unknown requirement is refused {#platform/FR-265/S2}
- **WHEN** a point's `id` is `platform/FR-9999` and no spec or open change holds it
- **THEN** the check fails naming the point, `id` and `platform/FR-9999`

#### Scenario: a point on an internal module is refused {#platform/FR-265/S3}
- **WHEN** a module with `@moduledoc tier: :internal` reads a settings key with `extension_point:` metadata
- **THEN** the check fails naming the module and saying the point's module must be public or extension tier

### Requirement: `platform/FR-266` - contributions to a point merge in one fixed order and are validated at read

Every point SHALL gather its contributions in one order: the kernel's, then each registered extension's in registration order (`platform/FR-072`), then the product's, then the host inventory's. By its declared `merge`:

- `:append`: a list is the concatenation in that order, and an entry equal to an earlier one is kept once at its first place. No contributor SHALL replace an earlier layer's entries.
- `:merge`: a map takes every contributor's keys. Two contributors giving one key different values SHALL be refused, naming the point, the key and both contributors.
- `:single`: one value. A second contributor SHALL be refused the same way, unless the point's requirement names the later layer as allowed to override it.

Each contribution SHALL be validated against the point's schema where the point is read (compile, boot or playbook derivation). A refusal SHALL name the point, the contributor, the field and the expected shape, and SHALL be raised before anything is started or written.

#### Scenario: a host's packages add to the platform's {#platform/FR-266/S1}
- **GIVEN** an `:append` point whose kernel entry is `[git, curl]`, a registered extension's `[zip]`, the product's `[qpdf, zip]` and the host inventory's `[poppler-utils]`
- **WHEN** the point is read
- **THEN** its value is `[git, curl, zip, qpdf, poppler-utils]`

#### Scenario: a conflicting map key is refused naming both {#platform/FR-266/S2}
- **WHEN** two registered extensions give a `:merge` point the key `:maintenance` with values 1 and 5
- **THEN** the read is refused naming the point, `:maintenance` and both extensions

#### Scenario: an invalid contribution names its field {#platform/FR-266/S3}
- **WHEN** the product contributes `%{name: 42}` to a point whose schema wants `name` as a string
- **THEN** the read is refused naming the point, the product, `name` and `string`, and nothing starts

### Requirement: `platform/FR-267` - each extension point ships a contract test a product runs

The package that owns a point SHALL ship, in its test kit, a test case that a contributor uses with its own contribution and that fails unless the contribution validates, merges in its place in the order of `platform/FR-266`, and takes effect where the point is read. The owning package's own suite SHALL run that case against a fixture contribution. A product SHALL prove each contribution it makes by running the case, and the declaration check (`platform/FR-265`) SHALL report a product contribution to a point whose case no product test uses.

#### Scenario: a product proves its contribution {#platform/FR-267/S1}
- **WHEN** a fixture product's test uses a point's contract case with its contribution
- **THEN** the test passes when the contribution is valid and in effect, and fails naming the point when the contribution is dropped from the product's declaration

#### Scenario: a contribution with no contract test is reported {#platform/FR-267/S2}
- **WHEN** a fixture product contributes to a point and no test of its uses the point's contract case
- **THEN** the check reports the point and the product's contribution

### Requirement: `platform/FR-268` - one command lists every extension point from code

`mix gatehouse.tier --points` SHALL list every extension point the product's compiled dependencies declare (`platform/FR-265`), read from their doc metadata and never from a hand-kept list, one row per point with its package, its callback, key or option, its spec id, contributors, merge, tier, contract test, `since` and, for a deprecated point, its replacement and removal task. `--json` SHALL print the same rows as a JSON list. `--search TEXT` SHALL keep the rows whose name, spec id or requirement title holds the text. The run SHALL print the extension contract version first. The lane-protocol and orchestrator skills SHALL tell an agent to run it before writing product code that bridges a platform seam.

#### Scenario: the catalog is read from code {#platform/FR-268/S1}
- **WHEN** a fixture package adds a callback with `extension_point:` metadata and is compiled
- **THEN** `mix gatehouse.tier --points` lists it with its spec id and every field, with no file edited by hand

#### Scenario: the catalog prints as JSON and filters {#platform/FR-268/S2}
- **WHEN** the task runs with `--json --search packages`
- **THEN** it prints a JSON list holding only the rows whose name, id or title holds `packages`

#### Scenario: the skills send an agent to the catalog {#platform/FR-268/S3}
- **WHEN** the shipped `lagrange-lane-protocol` and `lagrange-orchestrator` skills are read
- **THEN** each names `mix gatehouse.tier --points` in its step before product code is written

### Requirement: `platform/FR-269` - the extension contract is versioned, a deprecation keeps a shim and a break names its products

The extension contract SHALL carry one version, `MAJOR.MINOR`. A change that adds a point SHALL raise the minor version, and a change that removes a point or changes its merge, schema or contributors SHALL raise the major version. A deprecated point SHALL keep working through a shim that logs one warning per boot or compile naming the replacement, and its metadata SHALL name a removal date and the open change task that removes it. The check SHALL fail a deprecated point with no removal task, or whose task is in no open change. A major raise SHALL carry a `Breaking` changelog entry naming each point and an `Affects:` line naming every product known to contribute to it, or `none known`. `mix lagrange.upgrade` across a major raise SHALL print each removed or changed point the product contributes to.

#### Scenario: an added point raises the minor version {#platform/FR-269/S1}
- **WHEN** a change adds a point and leaves the contract version unchanged
- **THEN** the check fails naming the point and the version to write

#### Scenario: a deprecated point keeps working {#platform/FR-269/S2}
- **GIVEN** a point deprecated in favour of another, with a removal task in an open change
- **WHEN** a product contributes to the old point
- **THEN** its contribution takes effect, and one warning names the replacement and the removal task

#### Scenario: a shim with no removal task is refused {#platform/FR-269/S3}
- **WHEN** a deprecated point's metadata names no removal task, or a task no open change holds
- **THEN** the check fails naming the point

#### Scenario: a break names the products it affects {#platform/FR-269/S4}
- **WHEN** a change removes a point and raises the major version with a `Breaking` entry that has no `Affects:` line
- **THEN** the check fails naming the point and `Affects:`

## MODIFIED Requirements

### Requirement: `platform/FR-013` — a tenant's lifecycle is an extension point

`Lagrange.Tenancy.Lifecycle` SHALL define the steps of a tenant's lifecycle
(a plan change, offboarding, purge) as callbacks, run every participant
the configuration lists at each step within the step's transaction, and
refuse a step a participant refuses. The participants SHALL be named only
in configuration, never in Tenancy's source.

This is an extension point (`platform/FR-265`): contributors the packages
and the product; merge `:single` in the order of `platform/FR-266`, and the
product's list overrides the packages' list; each contribution is validated
where it is read; tier `extension`; contract test
`LagrangeTestKit.ExtensionPointCase`.

#### Scenario: participants are configured, not named {#platform/FR-013/S1}
- **WHEN** Tenancy's source and the lifecycle's configured participants are read
- **THEN** the participants include the Accounts, Billing, Metering, Storage and Hosting ones, and no Tenancy source file names any of those contexts

#### Scenario: a participant can refuse offboarding {#platform/FR-013/S2}
- **WHEN** a tenant is offboarded and one participant refuses with a reason
- **THEN** the tenant stays active and the error carries that reason
