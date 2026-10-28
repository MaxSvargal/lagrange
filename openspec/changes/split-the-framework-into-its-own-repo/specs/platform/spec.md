## REMOVED Requirements

### Requirement: `platform/FR-011` — the tenant SDK is its own tree and depends on no Axonn package

**Reason**: the `sdk/` tree is gone; every package lives under `packages/` with a role, and the requirement's scenarios no longer describe the tree.
**Migration**: re-added under the same id below, as one package tree whose roles limit dependencies.

## MODIFIED Requirements

### Requirement: `platform/FR-039` — a Design library names no Axonn module and tests with no database

The site fetcher, the fonts, the sandboxed browser and the canvas fold
SHALL each be an in-umbrella package under `packages/`: `axonn_site`,
`axonn_fonts`, `axonn_browser` and `axonn_canvas`. A package SHALL name
no `Axonn.` module. What it needs from the platform SHALL come through
an argument or a behaviour that the caller fills. A package SHALL NOT
depend on Ash, Ecto, Postgrex, Oban or Phoenix, or on an umbrella app,
so its own suite runs with no database. Its only path dependencies SHALL
be other packages and, for its tests, the `gatehouse` kit.
`ops/layers.exs` SHALL declare each package `library`.

The three egress proxies SHALL be one proxy in `axonn_browser`, so one
address policy decides every request a confined browser or CLI makes.

#### Scenario: a library names no Axonn module {#platform/FR-039/S1}
- **WHEN** the lib files of `axonn_site`, `axonn_fonts`, `axonn_browser` and `axonn_canvas` are read
- **THEN** each package exists and has lib files
- **AND** no lib file names a module that starts with `Axonn.`

#### Scenario: a library depends on nothing that needs a database {#platform/FR-039/S2}
- **WHEN** each package's `mix.exs` is read
- **THEN** it depends on none of `ash`, `ash_postgres`, `ecto`, `ecto_sql`, `postgrex`, `oban`, `phoenix` and `phoenix_live_view`, and on no umbrella app
- **AND** a path dependency points only at another package under `packages/`
- **AND** the package has its own `test/test_helper.exs`

#### Scenario: the layer declaration holds each library {#platform/FR-039/S3}
- **WHEN** the umbrella's `ops/layers.exs` is read
- **THEN** each of the four packages is under `library`
- **AND** the layer check reports no violation from a file in those packages

#### Scenario: Design keeps none of the moved code {#platform/FR-039/S4}
- **WHEN** Design's source is listed
- **THEN** none of the moved files is there, among them `reference/fetch.ex`, `reference/fonts.ex`, `render/`, `browser_sandbox.ex`, `variant/fold.ex` and `variant/person_edit/vocabulary.ex`
- **AND** none of `port/egress_proxy.ex`, `capture/egress_proxy.ex`, `capture/egress_bridge.ex` and `reference/forward_proxy.ex` is there

### Requirement: `platform/FR-004` — the resource kernel names no platform context

The `Lagrange.Resource` extension and `Lagrange.Scope`, with their checks,
changes, transformers and verifiers, SHALL live in the Mix project
`packages/lagrange_resource`. That project SHALL depend on `ash` and
`ash_postgres` and on no other runtime library, and SHALL NOT depend on
`apps/axonn`.

No module of the package SHALL name an `Axonn` module the package does not
define. What the kernel needs from the platform SHALL come from the
`:lagrange_resource` application environment: the operator check, the step-up
check and the audit change that `OperatorAccess` injects, the repo
`PlatformRepo` sets, and the tenant source `Scope` reads a tenant through.

A scope SHALL be built only for an active tenant, as before; which tenant
is active SHALL be the tenant source's answer.

#### Scenario: the package names nothing outside itself {#platform/FR-004/S1}
- **WHEN** every `Axonn.*` module name in the package's source is collected
- **THEN** each one is defined in the package

#### Scenario: an adopting resource gets the configured bypass and audit {#platform/FR-004/S2}
- **WHEN** a resource that adopts `OperatorAccess` is introspected
- **THEN** its first policies are the platform-admin bypass and the configured operator check
- **AND** its global changes include the configured audit change on create, update and destroy

#### Scenario: an inactive tenant gets no scope {#platform/FR-004/S3}
- **WHEN** `Lagrange.Scope.for_tenant/2` is called for a suspended tenant
- **THEN** it returns `{:error, :tenant_suspended}`
- **AND** for an active tenant it returns a scope whose `tenant_id/1` is that tenant's id

### Requirement: `platform/FR-005` — the kernel derives a domain's isolation cases

`Lagrange.Resource.Test.Isolation.cases(domain)` SHALL return one case
`{resource, kind}` for each resource of the domain whose policies isolate
on the tenant (`Lagrange.Resource.TenantIsolation.classify/1` answers
`{:recognised, _}`) and each of `:read`, `:update`, `:destroy` for which
the resource has a primary action. A resource whose policies do not
concern the tenant SHALL have no case.

#### Scenario: every case is a tenant-scoped resource and an action it has {#platform/FR-005/S1}
- **WHEN** the cases of a configured domain are derived
- **THEN** each case's resource classifies as recognised, its kind is one of read, update or destroy, and the resource has a primary action of that kind

#### Scenario: a resource that does not concern the tenant has no case {#platform/FR-005/S2}
- **WHEN** the cases of every configured domain are derived
- **THEN** no case names a resource that classifies as `:none`

### Requirement: `platform/FR-008` — the platform is a package below the engine and the products

Every context `ops/contexts.exs` places at layer `:l1` SHALL be compiled
from `packages/lagrange_platform` as the application `:lagrange_platform`. That
application SHALL depend on no umbrella app and not on `:lagrange_engine`.

#### Scenario: the platform's modules belong to its package {#platform/FR-008/S1}
- **WHEN** the modules of the application `:lagrange_platform` are listed
- **THEN** they include `Lagrange.Tenancy.Tenant`, `Lagrange.Accounts.User` and `Lagrange.Billing`, and the application `:axonn` lists none of them

#### Scenario: the package depends on nothing above it {#platform/FR-008/S2}
- **WHEN** the applications `:lagrange_platform` depends on are read
- **THEN** none of `:axonn`, `:axonn_web`, `:axonn_admin` or `:lagrange_engine` is among them

### Requirement: `platform/FR-010` — the host starts the platform as one child

The package SHALL provide `Lagrange.Platform.Supervisor`, which starts the
platform's processes; the host SHALL start the platform by putting that
child in its tree.

#### Scenario: one child runs the platform {#platform/FR-010/S1}
- **WHEN** the host application is running
- **THEN** `Lagrange.Platform.Supervisor` is a live, registered process

### Requirement: `platform/FR-013` — a tenant's lifecycle is an extension point

`Lagrange.Tenancy.Lifecycle` SHALL define the steps of a tenant's lifecycle
(a plan change, offboarding, purge) as callbacks, run every participant
the configuration lists at each step within the step's transaction, and
refuse a step a participant refuses. The participants SHALL be named only
in configuration, never in Tenancy's source.

#### Scenario: participants are configured, not named {#platform/FR-013/S1}
- **WHEN** Tenancy's source and the lifecycle's configured participants are read
- **THEN** the participants include the Accounts, Billing, Metering, Storage and Hosting ones, and no Tenancy source file names any of those contexts

#### Scenario: a participant can refuse offboarding {#platform/FR-013/S2}
- **WHEN** a tenant is offboarded and one participant refuses with a reason
- **THEN** the tenant stays active and the error carries that reason

### Requirement: `platform/FR-001` — a platform service names no framework or product module

A platform service SHALL NOT reference a module of a layer above it: the
framework (`Lagrange.Engine`, `Lagrange.ModelAccess`, `Axonn.ImageGeneration`,
`Lagrange.Tracing`) or a product or the shell (`Axonn.Build`, `Axonn.Design`,
`Axonn.Studio`, `Axonn.Release`). The platform services are the namespaces
ADR 0008 places in L1: `Accounts`, `Assets`, `Billing`, `Mailer`,
`Metering`, `Operators`, `Passkeys`, `Resource`, `Routing`, `Sandbox`,
`Scope`, `Storage`, `Tenancy` and `Workers`. A layer above reaches a platform
service by naming it. A platform service reaches a layer above only through
a behaviour that configuration names, a message on its own topic, or a value
passed into it.

The rule is measured on the source. A reference counts whether it is a
call, an alias, a struct, a relationship's destination or a module named in
a policy. A module assembled at run time from its name's segments, or
written as an atom, counts as a reference to that module. A reference inside
documentation does not count.

Every directory under `apps/axonn/lib/axonn` SHALL be a measured node with a
layer, so no platform code can sit outside the measurement. The build SHALL
fail when an upward edge from a platform service appears, naming the edge
and its count. Regenerating the domain-graph baseline SHALL NOT admit one,
because a test names those edges as absent independently of the baseline.

This is what lets platform services be lifted into their own app, and what
keeps a second product from inheriting the first one's code through them.
Platform services may still name each other.

#### Scenario: no platform service references a layer above it {#platform/FR-001/S1}
- **WHEN** the domain reference graph of `apps/axonn/lib/axonn` is measured
- **THEN** no node in L1 has an outbound reference to a node in L2 or L3
- **AND** a reference added from any of them fails the build with the edge named, even after the baseline is regenerated

#### Scenario: every directory is measured and has a layer {#platform/FR-001/S2}
- **WHEN** the directories under `apps/axonn/lib/axonn` are listed
- **THEN** each one is a node of the measured graph
- **AND** each node has exactly one layer, L1, L2 or L3

#### Scenario: a module assembled from its name is still a reference {#platform/FR-001/S3}
- **WHEN** a platform module names an upper-layer module through `Module.concat/1` over its name's segments, or through an `:"Elixir.Axonn..."` atom
- **THEN** the graph counts it as a reference to that module's node

### Requirement: `platform/FR-002` — hosting, image model access and tenant workers use the vocabulary's names

The context that hosts generated applications SHALL be the `Axonn.Hosting`
namespace and Ash domain. Image model access SHALL be `Lagrange.ModelAccess.Images`.
The tenant-fair Oban engine and the per-tenant worker base SHALL be in
`Lagrange.Tenancy`. No module SHALL be named under `Axonn.Sandbox`,
`Axonn.ImageGeneration` or `Axonn.Workers`. `Sandbox` remains the word for
an isolated runtime: the `ex_sandbox` and `ash_sandbox` libraries, and
columns and modules that name that runtime.

Hosting's storage and signals SHALL use its name. Its tables are prefixed
`hosting_`, its queues `hosting_`, and its telemetry events start with
`[:axonn, :hosting]`. No table, view, queue or stored job SHALL keep an old
name. A hosted application's own database, role and credential SHALL keep
the names they were created with, because they are external names, not
hosting's storage.

The `sandbox` capability keeps its name and ids, and the spec region
derived from `Axonn.Hosting` SHALL be written into it.

#### Scenario: no module lives under an old name {#platform/FR-002/S1}
- **WHEN** the umbrella's loaded modules are listed
- **THEN** none is under `Axonn.Sandbox`, `Axonn.ImageGeneration` or `Axonn.Workers`
- **AND** `Axonn.Hosting` is a configured Ash domain and `Axonn.Sandbox` is not

#### Scenario: a job stored under an old worker name runs {#platform/FR-002/S2}
- **WHEN** the database's relations and the stored Oban jobs are listed
- **THEN** no relation is named after a table `name-the-platform-contexts` renamed
- **AND** no job, in any state, has a worker under `Axonn.Sandbox` or `Axonn.Workers`, or a queue starting with `sandbox_`

#### Scenario: hosting's storage and signals use its name {#platform/FR-002/S3}
- **WHEN** the tables of `Axonn.Hosting`'s resources, the configured Oban queues and the telemetry events it emits are listed
- **THEN** every table and queue starts with `hosting_`, and every event with `[:axonn, :hosting]`
- **AND** no configured queue starts with `sandbox_`

#### Scenario: the hosting domain's derived spec region lands in the sandbox capability {#platform/FR-002/S4}
- **WHEN** `mix openspec.ash.sync --check` runs
- **THEN** it reads and writes `openspec/specs/sandbox/spec.md` for `Axonn.Hosting`, and no `openspec/specs/hosting/` is expected

### Requirement: `platform/FR-038` — the engine's source holds no product prompt, module or item word

The engine's source, `packages/lagrange_engine/lib/lagrange/engine`, SHALL hold only code
and prompts that any pipeline uses. A prompt, module or worker that one
product uses SHALL live with that product, and the product SHALL load
its own prompts. The engine SHALL name the units a flow fans out over as
items, never as lanes or variants. A run event kind that one product
records SHALL be declared by that product.

#### Scenario: the engine ships no product prompt {#platform/FR-038/S1}
- **WHEN** the engine's shipped prompt directory is listed
- **THEN** it holds no `capture.*` or `tool.*` file
- **AND** it holds none of the product sections `fragment.section.build`, `fragment.section.build.missing`, `fragment.section.design_issues` and `fragment.section.materialized_design`

#### Scenario: no product module is defined under the engine {#platform/FR-038/S2}
- **WHEN** the engine's source is read
- **THEN** none of `renders.ex`, `project_plan.ex`, `project_plan/`, `hosts.ex`, `protected_regions.ex`, `hand_written.ex`, `first_pass.ex`, `client_error.ex`, `client_error/`, `render_errors.ex`, `addressee_kind.ex`, `workers/send_held_brief_now_worker.ex` and `workers/start_held_brief_worker.ex` exists there
- **AND** no file under it defines a module whose name holds `HeldBrief`, `ProjectPlan`, `Renders` or `HandWritten`

#### Scenario: the engine speaks of items, not lanes or variants {#platform/FR-038/S3}
- **WHEN** the engine's source is searched for `lane` or `lanes` as a word or an identifier part, or for `variant_id`, `design_copy`, `proof_passed` or `proof_not_run`
- **THEN** no line matches

### Requirement: `platform/FR-054` — a resource adopts its tenant plumbing by naming one extension

A resource whose rows belong to one tenant SHALL be able to adopt its
tenant plumbing by naming one extension beside `Lagrange.Resource`. The
plumbing is:
- a required `tenant_id`;
- attribute multitenancy on it;
- an index on `[:tenant_id, :id]` for a Postgres resource;
- a read, update and destroy policy that each authorize only the caller's
  tenant's rows;
- the declaration that the resource is tenant-isolated, keyed by
  `tenant_id`.

`Lagrange.Resource` itself SHALL add none of this. A resource that names
nothing keeps exactly what it writes.

Each element the resource writes itself SHALL win, and adopting twice SHALL
add nothing the first adoption did not. The added policies SHALL come after
any operator bypass, so an operator keeps the reach the bypass grants. The
tenant isolation check SHALL grade the policies the resource ends up with,
whether written or added.

#### Scenario: naming the extension gives the resource its plumbing {#platform/FR-054/S1}
- **GIVEN** a resource that names the extension and writes only a create policy
- **WHEN** it compiles, and callers of two tenants read, update and destroy its rows
- **THEN** its policies, attribute, multitenancy and declarations equal those of the same resource written by hand, a Postgres resource gets the `[:tenant_id, :id]` index, and each caller reaches only its own tenant's rows

#### Scenario: what the resource writes itself wins {#platform/FR-054/S2}
- **GIVEN** a resource that names the extension and writes its own read policy, a global multitenancy and its own content declaration
- **WHEN** it compiles, and when the adoption runs a second time
- **THEN** its own read policy, global multitenancy and content declaration stand, update and destroy policies are added, and the second run adds nothing

#### Scenario: the isolation check grades the merged policies {#platform/FR-054/S3}
- **GIVEN** a resource that names the extension, and a later step that removes the tenant policies it added
- **WHEN** the resource compiles
- **THEN** the build fails, naming the resource's `isolated?(true)` claim

#### Scenario: the extension is refused without the resource extension {#platform/FR-054/S4}
- **GIVEN** a resource that names the extension but not `Lagrange.Resource`
- **WHEN** it compiles
- **THEN** the build fails, naming `Lagrange.Resource`

### Requirement: `platform/FR-032` — no Ash relationship points to a higher layer

`Ops.ReferenceLayers.reverse(references, layer_of)` SHALL return each
`{source, name, destination}` reference whose destination's layer is
above its source's (`:l1` below `:l2` below `:l3`), where `layer_of`
answers a source's or destination's layer, and SHALL raise naming the
source or destination when `layer_of` answers `nil`.
`Ops.ReferenceLayers.module_layer/1` SHALL answer the layer
`ops/contexts.exs` gives the context named by a module's second segment,
or `nil`. `Ops.ReferenceLayers.relationships(domains)` SHALL return one
reference per relationship of each resource of the domains, and one for
the `through` resource of each `many_to_many`. The `reference_layers`
precommit step SHALL fail when `reverse/2` over the configured domains'
relationships with `module_layer/1` is not empty, naming each reference.

#### Scenario: the configured domains hold no reverse relationship {#platform/FR-032/S1}
- **WHEN** `reverse/2` runs over the relationships of every configured domain with `module_layer/1`
- **THEN** it returns an empty list

#### Scenario: a platform relationship to a product resource is reported {#platform/FR-032/S2}
- **WHEN** `reverse/2` is given `{Axonn.Hosting.Project, :templates, Axonn.Design.Template}` and `{Axonn.Design.Variant, :run, Lagrange.Engine.Run}` with `module_layer/1`
- **THEN** it returns the first and not the second

#### Scenario: a module with no layer fails {#platform/FR-032/S3}
- **WHEN** `reverse/2` is given a reference whose destination is `Axonn.Nowhere.Thing`, with `module_layer/1`
- **THEN** it raises, naming `Axonn.Nowhere.Thing`

### Requirement: `platform/FR-043` — a reference made through a port may point up

`ops/ported_references.exs` SHALL list each reference a resource of a lower
layer makes to a destination its host configures, as `{source,
relationship, {app, config path}}`, or as `{source, relationship,
destination}` when the destination is a resource of the source's package
on the host's table. `Ops.ReferenceLayers.ported/0` SHALL return
`{source, relationship, destination}` for each entry, with the module the
config path names or the module the entry names, and SHALL raise naming an
entry whose path names nothing. `Ops.ReferenceLayers.without_ported(references, ported)`
SHALL return `references` without each relationship in `ported` and each
foreign key between the tables of a ported source and destination. The
`platform/FR-032` and `platform/FR-033` checks SHALL run `reverse/2` over
`without_ported/2` of their references.

#### Scenario: each ported reference is a relationship of a configured domain {#platform/FR-043/S1}
- **WHEN** `ported/0` runs against the test config
- **THEN** each reference it returns is among `relationships/1` of the configured domains

#### Scenario: a ported reference is dropped as a relationship and as its foreign key {#platform/FR-043/S2}
- **WHEN** `without_ported/2` is given `{Lagrange.Engine.Thread, :project, Axonn.Hosting.Project}` as ported, that relationship, another of the same source and destination, the foreign key from `engine_threads` to `hosting_projects`, and one from `engine_threads` to `engine_runs`
- **THEN** it returns the other relationship and the `engine_runs` key

### Requirement: `platform/FR-006` — a case seeds two tenants and proves one cannot reach the other

`Lagrange.Resource.Test.Isolation.check(case, tenants, opts)` SHALL seed a
row of the case's resource for each of two tenants and, acting with the
first tenant's scope, read, update or destroy the second tenant's row.
It SHALL answer `:isolated` when the second tenant's row was not
returned, not changed and not removed, and `{:leaked, detail}` otherwise.
`two_tenants/0` SHALL return two distinct active tenants with a scope
each.

#### Scenario: a tenant-scoped resource is isolated {#platform/FR-006/S1}
- **WHEN** the first read case of a configured domain is checked with two tenants
- **THEN** the answer is `:isolated`

#### Scenario: the check sees a leak {#platform/FR-006/S2}
- **WHEN** the same case is checked with `authorize?: false`
- **THEN** the answer is `{:leaked, _}`

### Requirement: `platform/FR-007` — every tenant-scoped resource is covered or excepted

`Lagrange.Resource.Test.Isolation.uncovered(domains, except)` SHALL list
each tenant-scoped resource of the domains that has no case and is not
in `except`. An exception SHALL carry a reason; one without SHALL raise.

#### Scenario: an exception needs a reason {#platform/FR-007/S1}
- **WHEN** a resource is excepted with an empty reason
- **THEN** `uncovered/2` raises, naming the resource

#### Scenario: the configured domains leave nothing uncovered {#platform/FR-007/S2}
- **WHEN** `uncovered/2` runs over the configured domains with the platform's exceptions
- **THEN** it returns an empty list

### Requirement: `platform/FR-009` — the platform writes through the configured repo

No platform module SHALL name `Axonn.Repo`; platform resources and
queries SHALL use the repo `config :lagrange_resource, :repo` names.

#### Scenario: no platform source names the app's repo {#platform/FR-009/S1}
- **WHEN** the package's source is searched
- **THEN** `Axonn.Repo` appears in no file

### Requirement: `platform/FR-014` — the SDK's generator and the library an application runs are two packages

The tenant SDK SHALL ship what writes an application and what a written
application names as two packages. `lagrange_gen` SHALL hold the generators,
the catalog items and the plan they apply, and an application SHALL list it
for development and test only. `lagrange_app` SHALL hold every SDK module that
generated code, or a check the platform runs inside an application, names.
`lagrange_app` SHALL NOT depend on Igniter or on `lagrange_gen`. Neither package
SHALL depend on an Axonn package or name an `Axonn.` module, and each SHALL
define modules only under its own root (`LagrangeGen`, `LagrangeApp`). The
catalog SHALL run a generator item as `mix lagrange_gen.gen.<id>`. A generated
application's `.gatehouse.exs` MAY name an `LagrangeGen` check, since its
gates run in development and test only (`verification/FR-066`).

#### Scenario: generated code names only the runtime library {#platform/FR-014/S1}
- **WHEN** an application with an entity and an operation is generated, and the SDK names in its files are collected
- **THEN** none outside `.gatehouse.exs` is an `AxonnKit.` or `LagrangeGen.` name, and each `LagrangeApp.` name is a module `lagrange_app` defines

#### Scenario: the runtime library has no Igniter dependency {#platform/FR-014/S2}
- **WHEN** `lagrange_app`'s dependencies and source are read
- **THEN** it lists no `igniter` dependency and no source file names `Igniter`

#### Scenario: neither package reaches into Axonn {#platform/FR-014/S3}
- **WHEN** the two packages' dependencies and modules are read
- **THEN** neither depends on an Axonn package or names an `Axonn.` module, `lagrange_app` does not depend on `lagrange_gen`, each defines modules only under its own root, and no package defines `AxonnKit`

#### Scenario: the catalog runs the generator package {#platform/FR-014/S4}
- **WHEN** a generator item is installed
- **THEN** the command the catalog runs is `mix lagrange_gen.gen.<id>`, and every item `lagrange_gen` ships is in the catalog

### Requirement: `platform/FR-015` — an application depends on the runtime library by version, and a vendored one is upgraded when it next builds

Until `lagrange_app` and `lagrange_gen` are published together with the rest of
the SDK, a generated application SHALL carry a copy of each under
`vendor/lagrange_app` and `vendor/lagrange_gen`, the release the platform ships,
and its `mix.exs` SHALL name `lagrange_app` in every environment and
`lagrange_gen` for development and test by the relative `path:` of that copy.
The platform SHALL write the copies when it generates or materializes the
application, installs a catalog item into it, or proves it, and SHALL
repoint an application whose `mix.exs` names either package by registry
version to its copies. When an application that vendors `axonn_kit` next
builds, the platform SHALL upgrade it before any generator or proof runs:
replace the dependency, rewrite every `AxonnKit` name in the application's
own files to its new module and remove `vendor/axonn_kit`. A vendored kit
file that differs from the release it was copied from SHALL be named for
the Coder, and SHALL NOT stop the upgrade or the build. An application that
already depends on `lagrange_app` SHALL NOT be upgraded. The platform SHALL
NOT change an application that is not being built.

#### Scenario: an application generated today vendors nothing and compiles {#platform/FR-015/S1}
- **WHEN** the platform generates an application with an entity and an operation, and it is compiled
- **THEN** its files hold no `vendor/axonn_kit` path, its `mix.exs` does not name `axonn_kit`, and it compiles

#### Scenario: a vendored application is upgraded and compiles {#platform/FR-015/S2}
- **WHEN** the upgrade runs on an application generated before this change, which vendors `axonn_kit`
- **THEN** `vendor/axonn_kit` is gone, no file outside `vendor/lagrange_gen` names `AxonnKit`, its `mix.exs` names `lagrange_app` by `path: "vendor/lagrange_app"`, and it compiles

#### Scenario: an edited vendored file is named, not fatal {#platform/FR-015/S3}
- **WHEN** the vendored application has edited `vendor/axonn_kit/lib/axonn_kit/samples.ex` and kept `LICENSE` as released
- **THEN** the upgrade succeeds and names `samples.ex` as edited, and not `LICENSE`

#### Scenario: an application on the runtime library is left alone {#platform/FR-015/S4}
- **WHEN** the upgrade runs on an application generated today
- **THEN** it runs no command, changes no file and reports nothing upgraded

#### Scenario: an application named by registry version is repointed {#platform/FR-015/S5}
- **WHEN** a proof restores an application whose `mix.exs` names `lagrange_app` and `lagrange_gen` by `~> 1.0` from the `axonn` organization, with no `vendor/` copy
- **THEN** its `mix.exs` names both by their `vendor/` paths, the copies equal the release, and a second restore writes nothing

#### Scenario: an application generated today carries the SDK release by path {#platform/FR-015/S6}
- **WHEN** the platform generates an application
- **THEN** its files under `vendor/lagrange_app` and `vendor/lagrange_gen` are the release the platform ships, and its `mix.exs` names `lagrange_app` by `path: "vendor/lagrange_app"` and `lagrange_gen` by `path: "vendor/lagrange_gen"` for development and test only

## ADDED Requirements

### Requirement: `platform/FR-011` — every package lives in one tree and declares the role that limits what it may depend on

Every Mix package SHALL live under `packages/`; there SHALL be no `sdk/`
tree. Every Mix package under `packages/` SHALL be assigned exactly one
role in `ops/layers.exs`: framework, platform, library (a standalone
library), tenant runtime or platform client. A library, tenant-runtime or
platform-client package SHALL NOT depend on a framework or platform package
or on an umbrella app. A platform package SHALL NOT depend on a framework
package. The catalog SHALL offer package items only from library,
tenant-runtime or platform-client packages.

#### Scenario: there is one package tree {#platform/FR-011/S1}
- **WHEN** the repository's package directories are listed
- **THEN** there is no `sdk/` directory, and `axonn_gen`, `axonn_app`, `axonn_ai`, `axonn_payments`, `axonn_test_kit`, `gatehouse` and `gatehouse_openspec` (or their renamed successors) are under `packages/`

#### Scenario: every package has exactly one role {#platform/FR-011/S2}
- **WHEN** each Mix package under `packages/` is looked up in `ops/layers.exs`
- **THEN** exactly one of the framework, platform, library, tenant-runtime and platform-client lists names its directory

#### Scenario: a package a tenant installs reaches into no framework {#platform/FR-011/S3}
- **WHEN** the dependencies of each library, tenant-runtime and platform-client package are read
- **THEN** none is a framework package, a platform package or an umbrella app

#### Scenario: the catalog offers only installable packages {#platform/FR-011/S4}
- **WHEN** the catalog's package items are listed
- **THEN** every item's package is a library, tenant-runtime or platform-client package under `packages/`, and the chat and payments items are among them

#### Scenario: every package depends only on the roles its own role allows {#platform/FR-011/S5}
- **WHEN** the runtime and test dependencies of every Mix package under `packages/` are read with each package's role
- **THEN** a library depends only on libraries; a tenant-runtime or platform-client package only on libraries and tenant-runtime packages; a platform package on no framework package; and no package on an umbrella app

### Requirement: `platform/FR-055` — no framework or platform code lives in an app

No file under `apps/` SHALL be assigned the framework or platform layer in
`ops/layers.exs`. Framework and platform code SHALL live only in packages,
so that every umbrella app holds product code alone. The migrations and
resource snapshots of a package's resources SHALL live in that package.

#### Scenario: the framework and platform lists name only packages {#platform/FR-055/S1}
- **WHEN** the framework and platform lists of `ops/layers.exs` are read
- **THEN** every path in them starts with `packages/`

#### Scenario: a framework or platform resource's migrations live in its package {#platform/FR-055/S2}
- **WHEN** the tables created by migrations under `apps/*/priv` are compared with the tables of resources a package defines
- **THEN** no migration under `apps/*/priv` creates or alters a table of a package's resource

### Requirement: `platform/FR-056` — a package depends on nothing outside the package tree

No package under `packages/` SHALL declare a path dependency that resolves
outside `packages/`, and no package SHALL depend on an umbrella app, so the
package tree can leave the repository whole. No package source SHALL name a
path of this repository outside its own directory, and a product SHALL
reach a package's source only through Mix's resolved dependency paths.

#### Scenario: every package path dependency stays in packages {#platform/FR-056/S1}
- **WHEN** every `path:` dependency in every `packages/*/mix.exs` is resolved
- **THEN** each resolves to a directory under `packages/`, and no dependency names an umbrella app

#### Scenario: no package source names a path of this repository {#platform/FR-056/S2}
- **WHEN** every `.ex` file under `packages/*/lib` is read
- **THEN** no string literal in it names `apps/` or a path outside the package's own directory, and no product module reads a package's source through a path to `packages/`

### Requirement: `platform/FR-057` — the framework does not carry the product's name

No package under `packages/` SHALL be named with the product's `axonn_`
prefix, and no package source SHALL define or name a module under the
product's `Axonn`, `AxonnWeb` or `AxonnAdminWeb` namespaces. No package
source SHALL name the product's OTP applications (`:axonn`, `:axonn_web`,
`:axonn_admin`): a package reads its configuration from its own OTP
application and emits telemetry under the `:lagrange` prefix. The product
SHALL keep those names.

#### Scenario: no package is named after the product {#platform/FR-057/S1}
- **WHEN** the Mix packages under `packages/` and their OTP application names are listed
- **THEN** none starts with `axonn_`

#### Scenario: no package source names a product module {#platform/FR-057/S2}
- **WHEN** every `.ex` and `.exs` file under `packages/*/lib` is read
- **THEN** none defines or names a module under `Axonn.`, `AxonnWeb.` or `AxonnAdminWeb.`, or one named `Axonn`, `AxonnWeb` or `AxonnAdminWeb`

#### Scenario: no package source names a product OTP application {#platform/FR-057/S3}
- **WHEN** every `.ex` and `.exs` file under `packages/*/lib` and `packages/*/config` is read
- **THEN** none names the atom `:axonn`, `:axonn_web` or `:axonn_admin`, so no package reads the product's configuration or emits an event under the product's prefix

### Requirement: `platform/FR-067` — a package's code names only modules its production dependencies define

A module under `packages/*/lib` SHALL name only modules defined in its own
package, in a package it depends on outside `only: [:dev, :test]`, or in a
package it declares `optional: true` and guards with `Code.ensure_loaded?/1`,
so the dependency graph `ops/layers.exs` checks is the graph the code
follows. No package's application tree SHALL be started from a package
below it in `ops/layers.exs`.

#### Scenario: a package names no module outside its production dependencies {#platform/FR-067/S1}
- **WHEN** every remote call, alias and `use` in `packages/*/lib` is resolved to the package that defines its module
- **THEN** each resolves to the package itself, a production dependency of it, or an optional dependency guarded by `Code.ensure_loaded?/1`

#### Scenario: no package's code reaches into another package's test support {#platform/FR-067/S2}
- **WHEN** the modules defined under `packages/*/test` are listed
- **THEN** no file under `packages/*/lib` names one of them
