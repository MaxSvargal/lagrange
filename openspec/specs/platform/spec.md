# platform Specification

## Purpose
The platform services below the products and the engine: tenancy, accounts,
billing, metering, routing, operators, storage and hosting, and the resource
kernel they and the engine share. A platform unit names nothing above it.

## Requirements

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

A scope that can write SHALL be built only for an active tenant, as before;
a read-only scope SHALL follow `platform/FR-246`. Which tenant is active SHALL be the tenant source's answer.

#### Scenario: the package names nothing outside itself {#platform/FR-004/S1}
- **WHEN** every `Axonn.*` module name in the package's source is collected
- **THEN** each one is defined in the package

#### Scenario: an adopting resource gets the configured bypass and audit {#platform/FR-004/S2}
- **WHEN** a resource that adopts `OperatorAccess` is introspected
- **THEN** its first policies are the platform-admin bypass and the configured operator check
- **AND** its global changes include the configured audit change on create, update and destroy

#### Scenario: an inactive tenant gets no scope {#platform/FR-004/S3}
- **WHEN** `Lagrange.Scope.for_tenant/2` is called for a suspended tenant without `access: :read`
- **THEN** it returns `{:error, :tenant_suspended}`
- **AND** for an active tenant it returns a scope whose `tenant_id/1` is that tenant's id

### Requirement: `platform/FR-030` — a context's exports are generated where mechanical and listed only where used

A context's exports SHALL be the modules its entry lists plus every Ash
domain the `:axonn` application configures in `ash_domains` that belongs
to the context, and every resource that domain declares. A generated
export SHALL NOT also be listed.

A reference SHALL be a module name written in code of another context. A
module's own definition SHALL NOT be a reference to it, and neither SHALL
configuration nor a worker name carried in job arguments: a stub kept so a
queued job under an old worker name still runs references only the module
it delegates to.

A listed export that no file outside its context names SHALL fail the
check and SHALL be named in the failure.

#### Scenario: a configured domain's resource is reached without being listed {#platform/FR-030/S1}
- **WHEN** a file of one context names a resource of another context's configured domain, and that context lists neither the domain nor the resource
- **THEN** the check reports no violation for it
- **AND** the same context listing that resource is reported as listing a generated export

#### Scenario: a module's definition does not reference it {#platform/FR-030/S2}
- **WHEN** a file of one context defines a module whose name falls in another context and delegates to a third context's module
- **THEN** the defined module is not a reference
- **AND** the delegation target is

#### Scenario: an export nothing outside names fails {#platform/FR-030/S3}
- **WHEN** a context lists an export that no file outside it names
- **THEN** the check reports that export

#### Scenario: the tree has no dead or generated listing {#platform/FR-030/S4}
- **WHEN** the check runs over the umbrella's lib trees
- **THEN** no listed export is unused and none is a generated export

### Requirement: `platform/FR-031` — each context's listed exports have a ceiling that only goes down

Each context SHALL have a ceiling on the number of exports it lists,
committed in the file `graph: [ceilings:]` names in `.gatehouse.exs`.
`mix gatehouse.graph` SHALL report a context that lists more or fewer
exports than its ceiling, naming the context and both numbers, until the
ceiling is set to the new count. A context without a ceiling SHALL be
reported the same way.

#### Scenario: a context above its ceiling fails {#platform/FR-031/S1}
- **WHEN** a context lists one export more than its ceiling
- **THEN** the check reports that context with its count and its ceiling

#### Scenario: a context below its ceiling fails until the ceiling is lowered {#platform/FR-031/S2}
- **WHEN** a context lists fewer exports than its ceiling
- **THEN** the check reports that context with its count and its ceiling until the ceiling is lowered to its count

#### Scenario: the tree matches its ceilings {#platform/FR-031/S3}
- **WHEN** the committed ceilings are compared with the listed exports
- **THEN** every context has a ceiling equal to its count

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

### Requirement: `platform/FR-033` — no foreign key points to a higher layer

`Ops.ReferenceLayers.table_layer(domains)` SHALL return a function
answering a table's layer: the layer of the resource of the domains whose
table it is, and `:l1` for a table no resource owns.
`Ops.ReferenceLayers.foreign_keys(repo)` SHALL return one
`{table, constraint, referenced_table}` per foreign key in the repo's
`public` schema. `reverse/2` over the foreign keys of the migrated
platform database with `table_layer/1` of the configured domains SHALL
be empty.

#### Scenario: the migrated database holds no reverse foreign key {#platform/FR-033/S1}
- **WHEN** `reverse/2` runs over `foreign_keys/1` of the migrated test database with `table_layer/1` of every configured domain
- **THEN** it returns an empty list, and `foreign_keys/1` returned at least one key

#### Scenario: a table no resource owns counts as the platform's {#platform/FR-033/S2}
- **WHEN** `table_layer/1` of every configured domain is asked for `oban_jobs` and for `design_variants`
- **THEN** it answers `:l1` for the first and `:l3` for the second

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

### Requirement: `platform/FR-009` — the platform writes through the configured repo

No platform module SHALL name `Axonn.Repo`; platform resources and
queries SHALL use the repo `config :lagrange_resource, :repo` names.

#### Scenario: no platform source names the app's repo {#platform/FR-009/S1}
- **WHEN** the package's source is searched
- **THEN** `Axonn.Repo` appears in no file

### Requirement: `platform/FR-010` — the host starts the platform as one child

The package SHALL provide `Lagrange.Platform.Supervisor`, which starts the
platform's processes; the host SHALL start the platform by putting that
child in its tree.

#### Scenario: one child runs the platform {#platform/FR-010/S1}
- **WHEN** the host application is running
- **THEN** `Lagrange.Platform.Supervisor` is a live, registered process

### Requirement: `platform/FR-012` — platform contexts reference only lower ranks

Every context `ops/contexts.exs` places at layer `:l1` SHALL declare an
integer `rank`. A reference from an L1 context to an L1 context of equal
or higher rank SHALL be an upward edge, and the domain graph check SHALL
fail while any upward edge exists.

#### Scenario: an upward reference is reported {#platform/FR-012/S1}
- **WHEN** the graph holds a reference from Tenancy to Billing and Tenancy ranks below Billing
- **THEN** `Gatehouse.Graph.Contexts.upward/2` returns that edge with its count

#### Scenario: every platform context is ranked {#platform/FR-012/S2}
- **WHEN** `ops/contexts.exs` is read
- **THEN** every `:l1` context has an integer rank

#### Scenario: the platform graph has no upward edge {#platform/FR-012/S3}
- **WHEN** the platform's references are measured
- **THEN** no L1 context references an L1 context of equal or higher rank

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

### Requirement: `platform/FR-020` — a live view keeps resource rows by folding their notifications

A live view that shows rows of a resource published over PubSub SHALL keep
them by folding each notification into the rows it holds, not by reading
the rows again. The fold SHALL keep a row while it satisfies the view's
condition and drop it once it does not, SHALL be idempotent, and SHALL keep
the newer version of a row when an older notification arrives after a newer
one. A resource that feeds such a view SHALL carry an update timestamp. A
module under the web app's live views SHALL NOT subscribe to a PubSub topic
by hand, outside a shrinking allowance.

#### Scenario: a decided host request leaves the open requests {#platform/FR-020/S1}
- **WHEN** the open host requests hold one request and a notification says it was dismissed, then a notification brings a new open request
- **THEN** the dismissed request is gone and the new one is held, with no read

#### Scenario: a duplicate or stale notification changes nothing {#platform/FR-020/S2}
- **WHEN** a request's newer notification is folded, then the same notification again, then an older one
- **THEN** the rows equal those after the newer notification alone

### Requirement: `platform/FR-021` — an action's side effects are declared and run from an outbox

A resource SHALL declare each side effect of its actions: what runs, on
which actions, under which idempotency key, how many times it is retried,
and under which condition it applies. Declaring the effect SHALL be enough
to make it happen. No caller and no change module SHALL enqueue it by hand.

The effect SHALL be recorded in the same transaction as the action. A
rolled-back action SHALL leave no effect behind, and nothing external SHALL
run before the commit. One effect name and key SHALL run at most once to
success, however many times it is recorded, including by concurrent
transactions.

A failing effect SHALL be retried up to its declared count. Each attempt
and its last error SHALL be recorded on the job that runs the effect,
where an operator can read them through the effect's receipt. The
action's result SHALL NOT depend on the effect: once the action has
committed, it has succeeded.

#### Scenario: a rolled-back action leaves no effect {#platform/FR-021/S1}
- **WHEN** an invitation is created inside a transaction that then rolls back
- **THEN** no `send_invitation` effect is recorded for it, and nothing ran before the rollback

#### Scenario: an effect key recorded twice runs once {#platform/FR-021/S2}
- **WHEN** the `send_invitation` effect of one invitation is recorded a second time and the effects run
- **THEN** the second recording reports a duplicate and the effect runs once

#### Scenario: a failing effect retries and records its error {#platform/FR-021/S3}
- **WHEN** an invitation is created and its mail effect fails twice
- **THEN** the invitation was created, and the effect's job shows two attempts, the last error, and a state that is neither completed nor discarded, which its receipt reads

### Requirement: `platform/FR-022` — tests capture effects instead of running them

In the test environment, a recorded effect SHALL NOT run until the test
asks for it. A test SHALL be able to assert that an effect was or was not
recorded for a name and key. A test SHALL be able to bind a fake for one
effect, for its own process and the processes it starts. A bound fake
SHALL run in place of the declared target when the test runs the effects.

#### Scenario: an effect is captured, not run {#platform/FR-022/S1}
- **WHEN** a test creates an invitation and asserts its `send_invitation` effect
- **THEN** the assertion passes, no mail is sent and no mail job is enqueued, and the effect runs only when the test runs the effects

### Requirement: `platform/FR-023` — no external call inside a transaction

A check SHALL read the source of every change and validation, and of
every action implementation whose action runs in a transaction. It SHALL
report each call to an external service (HTTP, mail delivery, a payment
provider, object storage, a subprocess) made from one, and each enqueue or
delivery made after the transaction. A call made by a declared effect's
target is not a finding. The external modules SHALL come from
configuration. The check SHALL fail the precommit gate
while the platform's source has a finding.

#### Scenario: the check flags an external call inside a change {#platform/FR-023/S1}
- **WHEN** the check reads a change module whose `change/3` posts with `Req` inside `after_action`, and a change that enqueues a job inside `after_transaction`
- **THEN** it reports both, each with its line and the call, and reports nothing for a change that only sets attributes

#### Scenario: the platform's changes make no external call {#platform/FR-023/S2}
- **WHEN** the check reads `apps/axonn/lib`
- **THEN** it reports no finding

### Requirement: `platform/FR-040` — a package's surface has a consumer outside it

`Gatehouse.PackageSurface.unused(package_root, consumer_roots)` SHALL return
one `{module, name, arity}` for every public function defined under
`<package_root>/lib` that no source file under `consumer_roots` calls.
A function marked `@impl` or `@doc false` is not surface, and a call from
the package's own `lib` or `test` does not count.
`Gatehouse.PackageSurface.options(package_root)` SHALL return the option names
in the `schema:` of every `Spark.Dsl.Entity` and `Spark.Dsl.Section` the
package declares, and `unused_options/2` those no consumer file uses.
`mix precommit` SHALL fail when a package has an unused export or option
that `<package_root>/surface.baseline` does not list, or more options
than `<package_root>/options.ceiling` allows. Both files only shrink, and
a raise needs a `Ratchet-Raise:` trailer. `surface.baseline` holds one
row per line: `unused <Module>.<name>/<arity>`, `option <name>`,
`data <file> <form>` or `env <file> <count>`, with `<file>` relative to
the package root. `options.ceiling` holds `options <n>`.
`Gatehouse.PackageSurface.check(package_root, consumer_roots)` returns `:ok` or
raises naming every row outside the baseline or over the ceiling.

#### Scenario: an export only its own package calls is reported {#platform/FR-040/S1}
- **WHEN** a package defines `Pkg.used/1`, `Pkg.unused/0`, `Pkg.internal/0` (called only from the package's `lib`) and `Pkg.handle/1` marked `@impl true`, and a consumer file calls `Pkg.used(1)`
- **THEN** `unused/2` returns `{Pkg, :internal, 0}` and `{Pkg, :unused, 0}`, and neither `used` nor `handle`

#### Scenario: a DSL option no consumer sets is reported {#platform/FR-040/S2}
- **WHEN** a package declares an entity whose schema has `retries` and `backoff`, and a consumer file writes `retries 3`
- **THEN** `options/1` returns both names and `unused_options/2` returns only `backoff`

#### Scenario: the check holds a package to its baseline and ceiling {#platform/FR-040/S3}
- **WHEN** `Gatehouse.PackageSurface.check/2` runs over a package with one unused export listed in `surface.baseline`, then with a second unused export added, then with an option over `options.ceiling`
- **THEN** the first returns `:ok`, and the second and third raise, naming the export and the ceiling

### Requirement: `platform/FR-041` — a package keeps its behaviour in code

`Gatehouse.PackageSurface.logic_as_data(package_root)` SHALL return one
`{file, line, form}` for every call to `Code.eval_string`,
`Code.eval_quoted`, `Code.eval_file` or `:erl_eval` under
`<package_root>/lib`. It SHALL also return one for every DSL schema
option or Ash `attribute` named `rule`, `rules`, `expression`,
`condition`, `script`, `steps` or `workflow` whose type is `:string`,
`:map`, `:term` or a list of them. `<file>` is relative to the package
root and `<form>` is a string: the call (`"Code.eval_string"`), or
`"attribute <name>"` or `"option <name>"`. `mix precommit` SHALL fail on an entry
`surface.baseline` does not list.

#### Scenario: an evaluator in a package is reported {#platform/FR-041/S1}
- **WHEN** a package's `lib` has one file calling `Code.eval_string/1` and one calling `Code.string_to_quoted!/1`
- **THEN** `logic_as_data/1` returns the first file's call and not the second

#### Scenario: a rule held as data is reported {#platform/FR-041/S2}
- **WHEN** a package declares `attribute :rules, :map`, `attribute :name, :string` and an entity option `condition: [type: :string]`
- **THEN** `logic_as_data/1` returns the `rules` attribute and the `condition` option, and not `name`

### Requirement: `platform/FR-042` — a package reads its environment in one module

`Gatehouse.PackageSurface.env_reads(package_root)` SHALL return one
`{file, line}`, `<file>` relative to the package root, for every call to `Application.get_env`, `fetch_env`,
`fetch_env!`, `get_all_env`, `compile_env` or `compile_env!` under
`<package_root>/lib`, except in the file defining the package's Config
module (`<Root>.Config`). `mix precommit` SHALL fail on a read
`surface.baseline` does not list.

#### Scenario: a read outside the Config module is reported {#platform/FR-042/S1}
- **WHEN** a package's `Pkg.Config` calls `Application.get_env/3`, and `Pkg.Worker` calls `Application.fetch_env!/2` and `Pkg.Config.get/1`
- **THEN** `env_reads/1` returns the `Pkg.Worker` call only

### Requirement: `platform/FR-026` — retention is declared on the resource

A resource whose rows expire SHALL declare a `:prune` destroy action that
removes rows older than its retention age and an AshOban scheduled action
that runs it. The retention age SHALL be read from application config so
an environment can change it. No Oban worker or cron entry outside the
resource SHALL delete that resource's rows. A row younger than the
retention age SHALL never be removed by a prune.

#### Scenario: an expired row is pruned, a young one kept {#platform/FR-026/S1}
- **WHEN** the scheduled prune runs with one effect run older than the retention age and one younger
- **THEN** the older run is gone and the younger remains

#### Scenario: no worker deletes outside the declaration {#platform/FR-026/S2}
- **WHEN** the Oban cron configuration is read
- **THEN** it holds no prune worker for a resource that declares `:prune`

### Requirement: `platform/FR-014` — the SDK's generator and the library an application runs are two packages

The tenant SDK SHALL ship what writes an application and what a written
application names as two packages. `lagrange_gen` SHALL hold the generators,
the catalog items and the plan they apply, and an application SHALL list it
for development and test only. `lagrange_app` SHALL hold every SDK module that
generated code, or a check the platform runs inside an application, names,
except the `Lagrange.Resource` extension, which `lagrange_resource` holds and
the generated application lists as a dependency (`platform/FR-251`).
`lagrange_app` SHALL NOT depend on Igniter or on `lagrange_gen`. Neither package
SHALL depend on an Axonn package or name an `Axonn.` module, and each SHALL
define modules only under its own root (`LagrangeGen`, `LagrangeApp`). The
catalog SHALL run a generator item as `mix lagrange_gen.gen.<id>`. A generated
application's `.gatehouse.exs` MAY name an `LagrangeGen` check, since its
gates run in development and test only (`verification/FR-066`).

#### Scenario: generated code names only the runtime library {#platform/FR-014/S1}
- **WHEN** an application with an entity and an operation is generated, and the SDK names in its files are collected
- **THEN** none outside `.gatehouse.exs` is an `AxonnKit.` or `LagrangeGen.` name, and each `LagrangeApp.` name is a module `lagrange_app` defines, and a `Lagrange.Resource` name is the one name outside `LagrangeApp.` that generated files may carry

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

### Requirement: `platform/FR-003` — a context is reached only through the modules it exports

Each context directory under `apps/axonn/lib/axonn`, and the top-level
modules taken together as the context `Axonn`, SHALL have one entry in
`ops/contexts.exs` that names its layer and the modules it exports. Every
exported module SHALL exist and belong to that context.

A reference from one context, or from `axonn_web` or `axonn_admin`, to a
module of another context SHALL name an exported module. A reference
counts whether it is written as an alias, a multi-alias
(`alias Axonn.X.{A, B}`), a `Module.concat` over the name or an
`:"Elixir.Axonn..."` atom. A context's modules MAY name each other freely.

A violation SHALL fail the build and SHALL name the calling file and the
unexported module, so the author either names an exported module or adds
the export to the target's entry in the same diff.

#### Scenario: a reference to an unexported module is reported {#platform/FR-003/S1}
- **WHEN** a module in one context names a module of another context that its entry does not export
- **THEN** the measure reports one violation naming the calling file and the target module
- **AND** the same reference from a module of the target context is not reported

#### Scenario: the tree has no violation {#platform/FR-003/S2}
- **WHEN** the measure runs over `apps/axonn/lib`, `apps/axonn_web/lib` and `apps/axonn_admin/lib`
- **THEN** it reports no violation

#### Scenario: the declaration covers every context and names only real modules {#platform/FR-003/S3}
- **WHEN** `ops/contexts.exs` is read
- **THEN** every directory under `apps/axonn/lib/axonn`, and `Axonn`, has exactly one entry with a layer
- **AND** every exported module is defined in a file of that context

#### Scenario: every way of naming a module counts {#platform/FR-003/S4}
- **WHEN** a file names `Axonn.Design.Reference` through `alias Axonn.Design.{Reference, Page}`, `Module.concat([Axonn, Design, Reference])` or `:"Elixir.Axonn.Design.Reference"`
- **THEN** each form yields the full module name `Axonn.Design.Reference`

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

### Requirement: `platform/FR-035` — a product declares the facts the platform serves it by

A platform service SHALL NOT enumerate the facts of one product. A release
holds one product, named in configuration, and that product SHALL declare:

- its identity: name, theme, default currency and payment provider;
- its notification subjects, each with its sender and its default;
- its notification channels, each with its adapter;
- its guidance kinds, in the order the person is asked;
- its languages beyond English, each with its name in itself and in English;
- its meters;
- its inbound webhook sources and their verifiers.

Plans and prices are not declared. They are billing records the product
seeds, and an operator can change them without a deploy. Deployment values
are not declared either. Domains, sender address, legal details and
credentials come from the release's runtime configuration, so one product
can run in several places without a code change. There is no separate brand
concept: a product's identity is part of its declaration.

A declaration that names a missing module, or a subject or kind the
platform already owns, SHALL fail the product's compilation, naming the
value and the file. The platform SHALL read the declaration at run time.
No platform module compiles against a product, so changing a declaration
recompiles no platform module.

A write of a subject or kind that the product does not declare SHALL be
refused, naming the field. A stored row that holds a value the product no
longer declares SHALL be kept and still read. The person sees their other
preferences and notifications unchanged, the row is skipped where it would
be acted on, and the skip is logged once with its value.

A notification SHALL be delivered through a channel port, on the
channels the product declares. Email is the only channel this change
provides.

#### Scenario: Axonn's declaration reproduces today's lists {#platform/FR-035/S1}
- **WHEN** the builder's release boots
- **THEN** the declared notification subjects, guidance kinds, meters and inbound sources equal today's, in today's order
- **AND** every mail Axonn sends today goes to the same recipients with the same content, from the sender address in runtime configuration

#### Scenario: a declaration that collides with the platform does not compile {#platform/FR-035/S2}
- **WHEN** a product declares the notification subject `:member_joined`, which the platform owns
- **THEN** the product's compilation fails
- **AND** the error names the subject and the declaring file

#### Scenario: an orphaned preference is tolerated {#platform/FR-035/S3}
- **WHEN** a person's notification preference names a subject the product no longer declares
- **THEN** reading their preferences returns the others unchanged and does not raise
- **AND** the notification path skips the orphaned row and logs its subject once

#### Scenario: the platform does not compile against the product {#platform/FR-035/S4}
- **WHEN** the compile-time dependency graph of the umbrella is computed
- **THEN** no platform module has a compile-time dependency on a product module
- **AND** adding a subject to the product's declaration recompiles no platform module

#### Scenario: a declared language needs no platform change {#platform/FR-035/S5}
- **WHEN** a product adds `locale :zh, name: "中文", english: "Chinese"` to its declaration
- **THEN** `zh` is a value a person's language can hold, labelled "中文", and a run in `zh` names Chinese to the model
- **AND** no platform module is recompiled and no platform file changes

#### Scenario: a language declared twice does not compile {#platform/FR-035/S6}
- **WHEN** a product declares `en`, or declares one language twice
- **THEN** the product's compilation fails, naming the language and the declaring file

### Requirement: `platform/FR-036` — framework source carries no product vocabulary

The framework SHALL describe processes in its own terms: run, step, stage,
gate, ask, artifact, tool, check, effect, spend. A seam that a product
implements SHALL receive its inputs as declared data, not as one product's
fields. The framework is the engine, model access, tracing, observability
and the shell. The words that belong to one product are lane, brief,
page, acceptance, capture, design, environment, deploy, publish, canvas and
project plan; a ceiling counts them in framework source. The ceiling
SHALL only go down, and a word whose count reaches zero SHALL be added to
the forbidden list. That is so a second product finds no field it must
fake to satisfy a seam.

#### Scenario: the vocabulary count never rises {#platform/FR-036/S1}
- **WHEN** a change adds an occurrence of a counted word to framework source
- **THEN** the build fails with the file, the word and the new count
- **AND** lowering a count passes and lowers the stored ceiling

#### Scenario: a prompt source takes declared inputs {#platform/FR-036/S2}
- **WHEN** a role that declares inputs `a` and `b` is prompted
- **THEN** the prompt source receives exactly those inputs as one map
- **AND** a role from a product that has no lanes, briefs or pages is prompted without any of those fields

### Requirement: `platform/FR-037` — a release holds the platform, the framework and one product

The umbrella SHALL build a release whose contents are the platform, the
framework and the products it names. A release without the app builder
SHALL start with:

- no hosting process;
- no `/gateway/v1` route;
- no hosting supervisor child;
- no Oban queue that only hosting uses.

Its platform SHALL serve sign-in, billing and notifications from that
product's declaration alone. The builder's release SHALL keep every
process, route and queue it has today.

#### Scenario: a fixture product boots without the builder {#platform/FR-037/S1}
- **WHEN** a release is built from the platform, the framework and a fixture product
- **THEN** it boots and a person can sign in, see the fixture's plans and receive the fixture's notification
- **AND** no hosting process, route or queue is present

### Requirement: `platform/FR-024` — the umbrella's lines are measured per layer from one declaration

`ops/layers.exs` SHALL assign each lib file of the umbrella to one layer:
`library`, `platform`, `framework` or `product`. A lib file is an `.ex`
or `.heex` file under `apps/*/lib` or `packages/*/lib`. The declaration
lists paths per layer. A path ending in `/` covers every file below it;
any other path covers one file. When more than one path covers a file,
the longest one decides. A file that no path covers is `unassigned`.

`Ops.Layers.measure/2` SHALL return the newline count of the lib files
per layer, `unassigned` included. `mix ops.layers measure
[--root DIR]` SHALL print one `<layer> <lines>` line per layer, so a
milestone's numbers can be reproduced and appended to the change.

#### Scenario: lines are counted per layer, the longest path deciding {#platform/FR-024/S1}
- **WHEN** a tree has lib files under a library, a platform, a framework and a product path, plus a framework path nested inside a product path, a lib file no path covers, and test files
- **THEN** the measure gives each layer the newline count of its lib files, the nested file counting for the framework
- **AND** the uncovered file counts as `unassigned`, and test files count for no layer

#### Scenario: the script prints the measure {#platform/FR-024/S2}
- **WHEN** `mix ops.layers measure --root DIR` runs on that tree
- **THEN** it exits 0 and prints one `<layer> <lines>` line per layer, with the same numbers

#### Scenario: the umbrella's declaration covers every lib file {#platform/FR-024/S3}
- **WHEN** the umbrella's `ops/layers.exs` is measured
- **THEN** no line is `unassigned`
- **AND** every declared path exists

### Requirement: `platform/FR-025` — a layer names only the public surface below it, and no product module

A module's layer is the layer of the file that defines it. A reference
counts whether it names an `Axonn`, `AxonnWeb` or `AxonnAdminWeb` module
in full, through an alias, or in any form `platform/FR-003` counts.

- A product file SHALL name a framework or platform module only when that
  module is exported in `ops/contexts.exs`, or is in the public or
  extension tier of its package (`platform/FR-060`).
- A framework, platform or library file SHALL NOT name a product module.
- A library file SHALL NOT name a framework or platform module.

`mix ops.layers check [--root DIR]` SHALL print each violation as
`<kind> <file> <module>`, where the kind is `private` or `upward`, and
then `layer violations: <count>`. In `mode: :report` it SHALL exit 0. In
`mode: :blocking` it SHALL exit non-zero when the count is above 0. The
umbrella's declaration SHALL be `:blocking` once the port is complete.

#### Scenario: a product file naming a private platform module is flagged {#platform/FR-025/S1}
- **WHEN** a product file names an exported platform module, an internal platform module and a product module
- **THEN** the only violation is `private`, naming that file and the internal module

#### Scenario: a framework file naming a product module is flagged {#platform/FR-025/S2}
- **WHEN** an engine file names a product module through an alias, and also names an internal platform module, and a web shell file names a product `AxonnWeb` module
- **THEN** both product references are `upward` violations
- **AND** the engine's reference to the platform module is not a violation

#### Scenario: report mode prints the count and exits 0 {#platform/FR-025/S3}
- **WHEN** the check runs in report mode on a tree with one violation
- **THEN** it prints the violation and `layer violations: 1`, and exits 0

#### Scenario: blocking mode fails on a violation only {#platform/FR-025/S4}
- **WHEN** the check runs in blocking mode
- **THEN** a tree with one violation exits non-zero and prints `layer violations: 1`
- **AND** a tree with none exits 0 and prints `layer violations: 0`

#### Scenario: the umbrella is a product on the framework {#platform/FR-025/S5}
- **WHEN** the umbrella's declaration is read and checked
- **THEN** its mode is `:blocking` and it has no violation

### Requirement: `platform/FR-049` — the web framework base names no product module

The web framework base, the module every web file builds on together
with the shell, the sign-in pages and the shared plugs and hooks, SHALL
name no product module. It SHALL learn the product's endpoint and router
from configuration.

The web composition SHALL be product: the OTP application that lists the
web children, the endpoint that orders the plugs and mounts the router,
and the plugs that decide a product's front door or cold start. Each
SHALL name the framework base and the base SHALL NOT name it.

The split SHALL change no route, plug, plug order, session option or
sign-in behaviour.

#### Scenario: no framework web file names a product module {#platform/FR-049/S1}
- **WHEN** the layer check runs over the umbrella
- **THEN** it reports no violation from a file under `apps/axonn_web/lib`

#### Scenario: the composition is product and the base is framework {#platform/FR-049/S2}
- **WHEN** the layer of each web composition file is read from the declaration
- **THEN** the application, the endpoint, the router and the front door and cold start plugs are product
- **AND** the base module, the identity announcement, the sandbox hook and the scope plug are framework
- **AND** the base module's verified routes use the endpoint and router configured for it

### Requirement: `platform/FR-044` — a product never names another product

Each product SHALL be its own layer in the layer declaration. A reference from
a file of one product to a module another product defines SHALL be a
`:sideways` violation, naming the file and the module.

#### Scenario: a sideways reference is a violation {#platform/FR-044/S1}
- **GIVEN** two product layers, `a` and `b`
- **WHEN** a file of `a` names a module of `b`
- **THEN** the layer check reports a `:sideways` violation naming the file and the module

### Requirement: `platform/FR-045` — a capability is shared below the products

The layer declaration SHALL have a `capability` layer. A capability file SHALL
NOT name a product module. A product file MAY name a capability module that
the capability lists as public.

#### Scenario: a capability naming a product is upward {#platform/FR-045/S1}
- **WHEN** a capability file names a product module
- **THEN** the layer check reports an `:upward` violation

#### Scenario: a product naming a capability's public module passes {#platform/FR-045/S2}
- **WHEN** a product file names a module the capability lists as public
- **THEN** the layer check reports nothing for it

### Requirement: `platform/FR-046` — layer violations only go down

The layer check SHALL compare the violation count with a recorded ceiling and
fail when the count exceeds it. When the ceiling is zero, the declaration's mode
SHALL be `:blocking`. A raise of the ceiling SHALL need a `Ratchet-Raise:`
trailer on its commit.

#### Scenario: a new violation fails the gate {#platform/FR-046/S1}
- **GIVEN** a ceiling of 67 and 67 violations
- **WHEN** a change adds one upward reference
- **THEN** the `layers` gate fails, naming the new violation

### Requirement: `platform/FR-047` — a layer owns its migrations

Every migration and resource snapshot SHALL live in the Mix project that defines
the resources whose tables it changes. A migration SHALL change only the tables
of one project's resources. A release SHALL list its migration paths in the
order platform, model access, engine, product, and SHALL run them in version
order.

#### Scenario: a migration touches one project's tables {#platform/FR-047/S1}
- **WHEN** every migration in every project is checked for the tables it changes
- **THEN** each changes only tables of resources its own project defines

#### Scenario: an existing database sees nothing new {#platform/FR-047/S2}
- **GIVEN** a database migrated before the split
- **WHEN** the release migrates after the split
- **THEN** no migration runs, and `schema_migrations` holds every listed version

### Requirement: `platform/FR-048` — a product's database holds no other product's tables

A product release's database SHALL be created from the platform's, model
access's, the engine's and that product's migrations only.

#### Scenario: the fixture product's database has no app-builder tables {#platform/FR-048/S1}
- **WHEN** a database is migrated with the fixture product's migration paths
- **THEN** it holds the platform and engine tables and none of the app builder's

### Requirement: `platform/FR-050` — a product's release sets up its database from the platform's helpers

The platform SHALL provide release helpers that act on the product's
configured repository:
- roles, migrations, ownership, verification and rollback;
- the operator commands;
- a runner that runs named steps in order.

A product's own release SHALL set up its database with these helpers and
no app-builder module. The runner SHALL stop non-zero at the first failing
step and name it.

#### Scenario: a product with no builder sets up its database {#platform/FR-050/S1}
- **GIVEN** a product with its own repository and release module and no app-builder module
- **WHEN** its setup runs against an empty database with a superuser given
- **THEN** the app role exists, every platform migration has run, ownership and the `PUBLIC` revoke hold, and verify reports ok

#### Scenario: the runner stops at the first failing step {#platform/FR-050/S2}
- **GIVEN** a product's setup listing the platform's steps and then two steps of its own, the first of which fails
- **WHEN** setup runs
- **THEN** the platform's steps have run, the failing step is named, the second step has not run, and setup exits non-zero

### Requirement: `platform/FR-051` — operator Mix tasks act on the product's repository

Every product SHALL have the operator Mix tasks, under the same names,
and each SHALL run against the repository the product configures:
- database roles, ownership and preflight;
- migrate;
- operator create, enable and disable;
- tenant purge and role grant;
- plan seed;
- agent configuration export, import and resolve.

#### Scenario: a second product's migrate task migrates its repository {#platform/FR-051/S1}
- **GIVEN** a product whose configured repository is not the app builder's
- **WHEN** an operator runs the migrate task and then the operator-create task for an email
- **THEN** that repository holds every platform migration and the operator, and the app builder's database is untouched

### Requirement: `platform/FR-052` — a product boots the platform from one list

The platform SHALL provide the list of processes every product starts:
- its repository and PubSub;
- the job queue over the product's domains;
- the repository's pool-size check;
- the platform, engine and model-access supervisors;
- interrupted-step resume, observability and authentication.

A product's own application SHALL start that list and add its own
processes. The list SHALL hold none of the app builder's processes.

The platform SHALL also provide:
- the checks every product runs before its tree starts: tracing, the
  delegated CLI guard and the stop grace;
- a default job config on the product's repository with every queue a
  platform, engine or model-access worker names, and the platform's and
  engine's sweeps. A product's own job config MUST merge into it, a
  queue at a time.

#### Scenario: a second product starts the platform without the builder's processes {#platform/FR-052/S1}
- **WHEN** a product's application starts the platform's list with its own repository
- **THEN** the platform, engine and model-access supervisors are running and no hosting, design or build process is

#### Scenario: the default job config runs every package worker {#platform/FR-052/S2}
- **GIVEN** a product with its own repository and a job config that adds one queue and changes one limit
- **WHEN** it builds the platform's default job config
- **THEN** every queue a platform, engine or model-access worker names is there, the added queue and the changed limit are there, the rest keep their defaults, and every scheduled sweep names a loaded worker

#### Scenario: a product runs the boot checks with no builder config {#platform/FR-052/S3}
- **GIVEN** a product with no app-builder module or config
- **WHEN** it runs the platform's boot checks
- **THEN** they pass

### Requirement: `platform/FR-053` — the engine's ports run over the platform without the builder

The platform SHALL implement the engine's store, meter, tenants and
workspace ports over its own contexts, so a product that runs flows
configures only its project resource and its hooks:
- `hosting:`, the module that provisions projects, environments, network
  grants and sandboxes;
- `run_failure:`, the module told when a run fails.

A product with no hosting hook SHALL get an answer from every hosting call:
a refusal for a write, an empty list for a read, and no sandbox. A run
failure with no hook SHALL be logged and SHALL NOT fail the run's
settlement.

#### Scenario: a product with no hosting hook gets answers, not a crash {#platform/FR-053/S1}
- **GIVEN** a product that configures no hooks
- **WHEN** the engine asks the workspace port to create a project, list environments, decide a host and run a command in a sandbox, and tells the tenants port that a run failed
- **THEN** the writes are refused with a reason, the list is empty, the host is refused, no sandbox runs, and the failure is reported unnotified

#### Scenario: a configured hook answers the engine {#platform/FR-053/S2}
- **GIVEN** a product whose `hosting:` and `run_failure:` hooks are its own modules
- **WHEN** the engine asks the workspace port to create a project and tells the tenants port that a run failed
- **THEN** the product's hosting module creates the project and its run-failure module receives the failure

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

### Requirement: `platform/FR-060` — every package module is public, extension or internal, and the tier is read from the module

Every module under a package's `lib` SHALL be in exactly one tier:

- **internal**: its moduledoc metadata says `tier: :internal`, or it sets
  `@moduledoc false`;
- **extension**: its moduledoc metadata says `tier: :extension` (a
  behaviour, a `use` macro or a Spark extension a product implements or
  declares with);
- **public**: any other module with a `@moduledoc`.

The layers check SHALL treat a module as nameable from another package or a
product only when it is public or extension. No hand-kept list of public
modules SHALL exist beside the tiers. A module with no `@moduledoc` at all
SHALL be reported, naming the file and the two attributes that place it.

#### Scenario: an internal module named across packages is a violation {#platform/FR-060/S1}
- **WHEN** a product file names `Pkg.Public`, `Pkg.Behaviour` (`tier: :extension`) and `Pkg.Helper` (`tier: :internal`)
- **THEN** the only violation is `private Pkg.Helper`

#### Scenario: a module with no moduledoc is placed by its author {#platform/FR-060/S2}
- **WHEN** a package adds a module with neither `@moduledoc` text nor `@moduledoc false`
- **THEN** the check fails naming the file and saying to write a moduledoc, with `tier: :extension` or `tier: :internal` where it is not public

#### Scenario: the docs and the check agree {#platform/FR-060/S3}
- **WHEN** a package's docs are built and its tiers are read
- **THEN** every module ExDoc lists is public or extension, extension modules are grouped together, and every internal module is absent from the docs

### Requirement: `platform/FR-061` — each package's API is a committed snapshot, and a break is written in its changelog

Each package SHALL commit an `api.snapshot` written by a tool from its
source: one row per public or extension module, per public function with its
arity, per callback, and per DSL section, entity and option. The check SHALL
fail when the snapshot differs from what the tool would write, naming the
rows and the command that rewrites it. When the rewrite removes or changes a
row, the package's changelog SHALL carry a `Breaking` entry under its next
version naming that row; otherwise the check SHALL fail naming the row.

#### Scenario: an added function only needs the snapshot rewritten {#platform/FR-061/S1}
- **WHEN** a public module gains `run/2` beside `run/1` and the snapshot is rewritten
- **THEN** the check passes with no changelog entry

#### Scenario: a removed function needs a Breaking entry {#platform/FR-061/S2}
- **WHEN** a public module's `run/1` is removed and the snapshot is rewritten without a changelog entry
- **THEN** the check fails naming `run/1` and the changelog
- **AND** with a `Breaking` entry naming `run/1` it passes

#### Scenario: a DSL option rename is a break {#platform/FR-061/S3}
- **WHEN** a Spark entity's option `retries` is renamed `attempts`
- **THEN** the snapshot shows one removed and one added option row, and the check requires a `Breaking` entry for `retries`

### Requirement: `platform/FR-062` — a product draws, routes and mounts the shell through three facades

The web kit SHALL let a product:

- draw every shell component after one `use` of the shell's UI module;
- mount the shell's browser, authentication and tenant pipelines with one
  router macro;
- attach every shell live hook with one `on_mount` module.

The shell's component, plug and live-hook modules SHALL be internal. A
product SHALL need no other web-kit module to render a page, route it behind
the shell's sign-in, and run it in a tenant's live session.

#### Scenario: a fixture product renders a signed-in page through the facades alone {#platform/FR-062/S1}
- **GIVEN** a fixture product whose router, layout and one LiveView name only the three facades
- **WHEN** a signed-in member opens the page, opens its dialog and switches its tabs
- **THEN** the page answers inside the member's tenant, the dialog opens, the tab's panel shows, and the layers check reports no violation in the fixture

#### Scenario: a component module is not nameable {#platform/FR-062/S2}
- **WHEN** a product file names a single shell component module directly
- **THEN** the layers check reports it as `private`, and its fix names the UI facade

### Requirement: `platform/FR-063` — a package's DSL is documented from its declaration and its errors name the fix

Every Spark extension in a package's extension tier SHALL have a DSL
reference in the package's docs generated from its declaration, and the
check SHALL fail when the reference differs from what the generator would
write. Every DSL error a package raises at compile time SHALL name the DSL
path it is about and say what to write instead.

#### Scenario: a new option appears in the reference {#platform/FR-063/S1}
- **WHEN** a Spark entity gains an option and the reference is not regenerated
- **THEN** the check fails naming the extension and the command that regenerates its reference

#### Scenario: a verifier error points at the line and the fix {#platform/FR-063/S2}
- **WHEN** a product declares a pipeline whose stage names a role it never declared
- **THEN** compilation fails with an error naming the `stages` path, the stage, the missing role, and the declaration to add

### Requirement: `platform/FR-064` — compile-time coupling between modules only goes down

Each umbrella app and package SHALL have a ceiling on its count of
compile-connected dependencies (`mix xref graph --label compile-connected`).
When the count rises above the ceiling, the check SHALL report it as a
finding naming the modules whose edges are new, and SHALL NOT fail for it
(`testing/FR-059`). The ceiling SHALL only go down, as the other ceilings
do (`verification/FR-050`).

#### Scenario: a new compile-time edge is caught {#platform/FR-064/S1}
- **WHEN** a module starts calling another module's macro at compile time, raising the app's count by one
- **THEN** the check reports a finding naming the two modules and the ceiling, and exits 0 for it

### Requirement: `platform/FR-065` — a generated starter product builds and runs from the public surface alone

The framework SHALL provide an installer that generates a product with a
product declaration, the platform boot, a repo, one resource and one
pipeline with one role. The generated product SHALL compile with warnings
as errors, and its generated tests SHALL drive its pipeline to completion
with the model-access fake and no network. It SHALL name no module tiered
internal. The framework's gates SHALL generate and test it, and SHALL fail
naming the file and module when any of this stops holding.

#### Scenario: a fresh starter runs its pipeline {#platform/FR-065/S1}
- **WHEN** the installer generates a product into an empty directory against the framework's packages and its tests run
- **THEN** compilation has no warning, and a run of its pipeline completes with the fake's answer recorded

#### Scenario: an internal module in the starter is caught {#platform/FR-065/S2}
- **GIVEN** the installer's templates are changed to call a module tiered internal
- **WHEN** the gate step runs
- **THEN** it fails naming the generated file and the internal module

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

### Requirement: `platform/FR-068` — the product is checked at boot

A release SHALL refuse to boot when `config :lagrange_kernel, product:` is
unset or names a module that is not a product declaration, with a message
that names the key and the file to set it in. The same boot SHALL run every
registered boot check over the loaded declaration and report all failures in
one message. Until 2026-12-31 a kernel key set only under
`config :lagrange_platform` SHALL be read as if set under
`config :lagrange_kernel`, and the boot SHALL log one warning naming every
such key.

#### Scenario: no product, no boot {#platform/FR-068/S1}
- **WHEN** a release starts with no `product:` configured
- **THEN** the boot stops before any child starts
- **AND** the message names `config :lagrange_kernel, product:` and `config/config.exs`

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
- **WHEN** a product's own child list contains `Lagrange.Storage.Repository.Guard`, as axonn's does before its pin bump
- **THEN** the release boots, and the guard runs as a boot check rather than as a kernel child

#### Scenario: a kernel key left under `:lagrange_platform` boots with one warning {#platform/FR-068/S6}
- **WHEN** a product sets `identity_from` only under `config :lagrange_platform`
- **THEN** the identity check passes on that value
- **AND** the checks report one warning naming `:identity_from` and `config :lagrange_kernel`

### Requirement: `platform/FR-070` — a serving release reads configuration, not the OS environment

Framework code that runs while a release serves SHALL read deployment values
from application configuration, which the product sets in its runtime
configuration, and SHALL NOT read OS environment variables. Tooling that runs
outside a serving release, the test kit, child-process environment
passthrough and code compiled into generated applications are exempt.

#### Scenario: a product maps its own variable {#platform/FR-070/S1}
- **WHEN** a product sets the identity base URL from `REELSBERRY_BASE_URL` in its runtime configuration and exports no `IDENTITY_BASE_URL`
- **THEN** sign-in links carry that URL

#### Scenario: an unset secret is reported at boot, not mid-action {#platform/FR-070/S2}
- **WHEN** a release starts without the metering deidentification key configured
- **THEN** the boot reports the missing key by its config name
- **AND** no tenant deletion fails halfway on it

#### Scenario: a missing identity key stops the boot {#platform/FR-070/S3}
- **WHEN** a release starts with `identity_from` unset and a deidentification key of 16 bytes
- **THEN** the boot raises once, naming `identity_from` and the short key
- **AND** no child of the supervision tree starts

#### Scenario: both rates keys are set during the rename window {#platform/FR-070/S4}
- **WHEN** a product sets `Lagrange.Billing, rates:` and the old `Lagrange.Billing.Rates, rates:` to different values
- **THEN** conversions use the `Lagrange.Billing` rates
- **AND** the boot logs one warning naming the old key

### Requirement: `platform/FR-071` — platform workers run on platform queues

The platform SHALL run its own workers and scheduled actions only on queues
it declares, and SHALL declare no queue named for a product capability. A
job already enqueued on a queue the platform stopped using SHALL still run
where a product keeps that queue, and SHALL be enqueued again on the new
queue by its schedule where none does.

#### Scenario: housekeeping runs without hosting {#platform/FR-071/S1}
- **WHEN** a product with no hosting capability boots with the platform's queues
- **THEN** passkey challenge expiry, idempotency-key pruning and the asset sweep run
- **AND** no queue named `hosting_reconcile` is started by the platform

#### Scenario: housekeeping does not wait behind hosting {#platform/FR-071/S2}
- **WHEN** a hosting reconcile job is executing in axonn
- **THEN** a due passkey challenge expiry job starts without waiting for it

#### Scenario: a stranded old job does not block the new schedule {#platform/FR-071/S3}
- **WHEN** a passkey challenge expiry job sits `available` on `hosting_reconcile` in a product that runs no such queue
- **THEN** the next scheduled expiry is inserted on `maintenance` and runs
- **AND** the stranded job is not counted as a duplicate of it

### Requirement: `platform/FR-077` — a product that does not register billing runs no billing work

A product whose declaration does not register `Lagrange.Billing.Extension`
SHALL start no billing queue, schedule or webhook route, SHALL refuse to
seed plans with an error naming the extension, and SHALL answer a payment
provider's webhook with a status the provider retries.

#### Scenario: an opted-out product starts no billing work {#platform/FR-077/S1}
- **WHEN** a product declares `extensions do extension Lagrange.ModelAccess.Extension end`
- **THEN** no `billing_events` queue and no billing cron start
- **AND** a product with no `extensions` section starts both, as today

#### Scenario: seeding plans without billing is refused {#platform/FR-077/S2}
- **WHEN** `mix lagrange.billing.seed_plans` runs in a product that does not register billing
- **THEN** it exits non-zero naming `Lagrange.Billing.Extension`
- **AND** no plan row is written

#### Scenario: a Stripe event to an opted-out product is retried, not lost {#platform/FR-077/S3}
- **WHEN** Stripe posts to `/webhooks/stripe` on a product that does not register billing
- **THEN** the product answers 404 and stores nothing

### Requirement: `platform/FR-078` — tenant tables carry derived row-level security behind one switch

Every table of a resource that declares tenant content or tenant isolation
SHALL get a row-level security policy derived from that declaration and
emitted into the generated migrations. The policy SHALL admit only rows
whose tenant equals the transaction-local `lagrange.tenant` setting.
Enforcement SHALL stay off until the product enables it with one config
switch. The platform repo SHALL set the tenant only transaction-locally.

#### Scenario: a new tenant resource gets a policy {#platform/FR-078/S1}
- **WHEN** a resource declaring `tenant_content` is added and `mix ash.codegen` runs
- **THEN** the migration creates its policy on the tenant key

#### Scenario: off by default {#platform/FR-078/S2}
- **WHEN** the migrations run and the switch is unset
- **THEN** each policy exists and row-level security is not enabled on its table

#### Scenario: on, another tenant's row is invisible {#platform/FR-078/S3}
- **WHEN** RLS is enabled and a raw query in tenant A's transaction selects tenant B's row
- **THEN** no row is returned

#### Scenario: the setting does not outlive the transaction {#platform/FR-078/S4}
- **WHEN** a transaction sets tenant A and commits, and the next checkout of the same connection reads `current_setting('lagrange.tenant', true)`
- **THEN** it reads NULL

#### Scenario: a system path reads across tenants {#platform/FR-078/S5}
- **WHEN** RLS is enabled and the purge runs on the system repo
- **THEN** it removes the offboarded tenant's rows and no other tenant's

### Requirement: `platform/FR-072` — a package contributes to a product through one extension contract

A package SHALL add supervised children, job queues, scheduled jobs,
capabilities, migrations and boot checks to a product only through the
extension contract, and a product SHALL run exactly the extensions its
declaration registers, the platform's services by default. A child, queue
or schedule whose extension requires a capability the product does not
hold SHALL NOT start. Two extensions declaring the same queue with
different limits, or claiming the same capability, SHALL stop the boot
naming both. An extension that requires a capability no registered
extension provides SHALL stop the boot naming the extension and the
capability. Kernel services, and the extensions an installed package's
application env lists under `always:`, SHALL always run and SHALL NOT be
registered. With no `extensions` section the registered set SHALL be the
extensions the installed packages' application env lists under `default:`,
ordered by application (billing, model access and storage when those three
are installed); an empty section SHALL register none. A declared section that leaves out
a default extension SHALL log one warning naming it, unless the section
names it under `leaves_out`. The kernel's code
SHALL name no package that contributes through this contract.

#### Scenario: a registered extension starts {#platform/FR-072/S1}
- **WHEN** a product registers an extension declaring a child and a queue
- **THEN** the release starts both after the core children

#### Scenario: an unheld capability starts nothing {#platform/FR-072/S2}
- **WHEN** an extension's queue requires `:app_hosting` and the product does not hold it
- **THEN** the queue does not start, and the product's other queues do

#### Scenario: a module that is not an extension does not compile {#platform/FR-072/S3}
- **WHEN** a product's `extensions` section names a module that does not implement the contract
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: conflicting queues stop the boot {#platform/FR-072/S4}
- **WHEN** two registered extensions declare `:maintenance` with limits 1 and 5
- **THEN** the boot stops naming both extensions and the queue

#### Scenario: a missing required capability stops the boot {#platform/FR-072/S5}
- **WHEN** a product registers a fixture extension that requires `:fixture_capability` and no registered extension provides it
- **THEN** the boot stops with one message naming the fixture extension and `:fixture_capability`

#### Scenario: no section runs today's set, an empty section the kernel only {#platform/FR-072/S6}
- **WHEN** one product declares no `extensions` section and another declares an empty one
- **THEN** the first starts the billing, model access and storage children and queues, as `children/3` does today
- **AND** the second starts only the kernel prefix, the engine and the kernel services

#### Scenario: an extension named twice does not compile {#platform/FR-072/S7}
- **WHEN** a product's `extensions` section names `Lagrange.Billing.Extension` twice
- **THEN** compilation fails naming the module and the declaring file

#### Scenario: an invalid extension config key stops the boot {#platform/FR-072/S8}
- **WHEN** an extension's `config_keys/0` declares `rates` as a string and the product sets it to a list
- **THEN** the boot stops naming the extension, the key and the expected type

#### Scenario: a stale `ash_domains` list warns and boots {#platform/FR-072/S9}
- **WHEN** a product's `ash_domains` app env omits a domain a registered extension declares
- **THEN** the release boots
- **AND** logs one warning naming the missing domain and the extension

#### Scenario: an unregistered extension's queued jobs wait {#platform/FR-072/S10}
- **WHEN** a product stops registering an extension while jobs sit `available` on its queue
- **THEN** those jobs are neither run nor discarded
- **AND** the boot logs one warning naming the queue and its job count

#### Scenario: the installed packages name the default set and the always-running layers {#platform/FR-072/S11}
- **WHEN** storage's application env lists no extension, billing's lists a fixture extension under `always:`, and the product declares no `extensions` section
- **THEN** the registered set is model access alone
- **AND** the fixture extension's child and the engine start unregistered

#### Scenario: a default left out on purpose is not warned about {#platform/FR-072/S12}
- **WHEN** a product's `extensions` section registers model access and names `Lagrange.Billing.Extension` under `leaves_out`
- **THEN** the boot warns about no billing extension, still warns about storage, and starts no billing queue

### Requirement: `platform/FR-073` — the boot checks run on demand

`mix lagrange.doctor` SHALL run every boot check the release runs at boot,
without starting the product's supervision tree, and SHALL print one line
per check with its status and, for a failing check, the key or command that
fixes it. It SHALL exit non-zero when any check fails. With `--json` it
SHALL print the same results as a JSON list. It SHALL never print a
configuration value. It SHALL also fail on each framework name in the
product's shipped source that no compiled framework code knows, naming the
file and line, since such a name compiles without a warning and crashes at boot.
A branch guarded by `Application.compile_env` or `Mix.env` stays out of that
scan, since it may name what only that build compiles.

#### Scenario: every failure is reported in one run {#platform/FR-073/S1}
- **WHEN** a product has no `product:` key and an extension's required key is missing
- **THEN** the doctor prints a failing line for each, naming the key, and exits non-zero

#### Scenario: a healthy product passes {#platform/FR-073/S2}
- **WHEN** every boot check passes
- **THEN** the doctor prints an `ok` line per check and exits zero

#### Scenario: the results print as JSON {#platform/FR-073/S3}
- **WHEN** the doctor runs with `--json`
- **THEN** it prints a JSON list with each check's name, status and fix, and no configuration value

#### Scenario: a product names a module its pin removed {#platform/FR-073/S4}
- **WHEN** a product's child list names a framework module no compiled application holds
- **THEN** the doctor prints a failing `named_modules` line with the file, the line and the name, and exits non-zero

#### Scenario: a sandbox credential key the boot would refuse {#platform/FR-073/S5}
- **WHEN** `SANDBOX_CREDENTIAL_KEY` holds a value that does not decode to 32 bytes
- **THEN** the doctor prints a failing line naming the key and the command that makes one, with no part of the value, and exits non-zero

### Requirement: `platform/FR-074` — an extension installs in one idempotent command

Each extension package SHALL ship an Igniter task `<package>.install` that
adds the extension to the product's `extensions` section and writes no key whose value
equals a default. It SHALL list each required key the product has not set. Running it a
second time SHALL change no file. It SHALL never overwrite a value the product already
sets.

#### Scenario: an extension is installed {#platform/FR-074/S1}
- **WHEN** `mix igniter.install lagrange_storage` runs in a product without storage
- **THEN** the product's `extensions` lists storage, no copied default is in its config, and the doctor passes

#### Scenario: a second install changes nothing {#platform/FR-074/S2}
- **WHEN** the same installer runs again
- **THEN** no file changes

#### Scenario: a required key is left to the product {#platform/FR-074/S3}
- **WHEN** an extension declares a required key with no default and the installer runs
- **THEN** no value is written and the installer's report names the key

### Requirement: `platform/FR-075` — a pin bump runs in one command

`mix lagrange.upgrade <ref>` SHALL move the product's Lagrange pin to
`<ref>`, update its dependencies, run every upgrader that the product's
packages ship for the change between the old and the new ref, run
`mix usage_rules.sync --yes` in `dev` when the product's `mix.exs` holds a
`usage_rules:` config, run the product's precommit gate and write a commit
message file holding the new ref and the changes between the refs to the
packages the product uses. It SHALL NOT commit. With `--dry-run` it SHALL
write no file.

#### Scenario: a pin bump rewrites a renamed module {#platform/FR-075/S1}
- **WHEN** the new ref renames a module the product calls and ships its upgrader
- **THEN** the product's call names the new module, the gate result is printed and the message file lists the rename

#### Scenario: a dry run writes nothing {#platform/FR-075/S2}
- **WHEN** the task runs with `--dry-run`
- **THEN** it prints the diff and the message, and no file changes

#### Scenario: a pin bump resyncs the skills before the gate {#platform/FR-075/S3}
- **WHEN** the product's `mix.exs` holds a `usage_rules:` config and the shell exports `MIX_ENV=test`
- **THEN** `usage_rules.sync` runs in `dev` at the new pin, after the upgraders and before `precommit`

#### Scenario: a dry run plans the resync only where it would run {#platform/FR-075/S4}
- **WHEN** the task runs with `--dry-run`
- **THEN** the plan lists `usage_rules.sync` for a product with the config and not for one without, and nothing runs

### Requirement: `platform/FR-076` — the starter is exercised end to end

The gate SHALL generate the starter product, install one extension with its
installer, pass the doctor, boot the release, run one pipeline to a settled
state, and syntax-check the host playbook it generates. A failure SHALL
name the stage that failed.

#### Scenario: the starter runs a pipeline after an install {#platform/FR-076/S1}
- **WHEN** the starter is generated and storage is installed into it
- **THEN** the doctor passes, the release boots and `summarize` settles

#### Scenario: the starter's playbook passes the syntax check {#platform/FR-076/S2}
- **WHEN** `mix lagrange.host.playbook` writes the starter's playbook
- **THEN** `mix host.converge --dry-run -- --syntax-check` passes over it

### Requirement: `platform/FR-079` — a product knows the framework checkout only to resolve its dependencies

A product SHALL name the framework checkout only where its `mix.exs` files
resolve path dependencies. Those files SHALL resolve it in one private
function, `LAGRANGE_PATH` else the default checkout. A product SHALL NOT
evaluate a `lagrange.exs` file, import a package's `config/*.exs` file, or
name a package's migrations directory. Code outside `mix.exs` and config
that needs the checkout, in a project that reaches `lagrange_kernel`, SHALL
call `Lagrange.Product.framework_root/0`. A test helper SHALL take the
framework's migrations from `LagrangeTestKit.migration_paths/0`.
`lagrange_kernel.upgrade` SHALL move a product from the old layout to this one,
rewriting each evaluation of `lagrange.exs` in any source file. It SHALL keep
`lagrange.exs` while a source still names it, and report each such place, and it
SHALL list each line of prose (a Markdown, YAML or text file, or a source comment)
that names `lagrange.exs`, by file and line, without blocking or rewriting it. It
SHALL remove each framework key whose value equals the package's default, and SHALL
NOT write a package's default into a product. A package's own suite wiring (its test
repo's connection, its fixtures) SHALL stay in the package.

#### Scenario: a fresh starter knows no checkout {#platform/FR-079/S1}
- **WHEN** the starter is generated with `--packages`
- **THEN** `Lagrange.Product.Wiring.findings/1` reports nothing, and its `mix.exs` resolves the packages through `lagrange/1`

#### Scenario: the upgrade moves a product off the old layout {#platform/FR-079/S2}
- **WHEN** `lagrange_kernel.upgrade` runs on a product shaped like Reelsberry: it has `lagrange.exs`, imports package config files per environment and lists package migration directories
- **THEN** `lagrange.exs` is gone, no file evaluates it, each environment keeps only the values that differ from a package's default, `config/config.exs` names no `AXONN_` variable and no package test repo or fixture, the test helper calls `LagrangeTestKit.start_platform/1` with the definition, and the findings are empty

#### Scenario: a reintroduced config import is caught {#platform/FR-079/S3}
- **WHEN** a product's config imports a package's `config/*.exs` again
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file and line

#### Scenario: a source the upgrade cannot rewrite keeps the file {#platform/FR-079/S4}
- **WHEN** `lagrange_kernel.upgrade` runs on a product with a source that builds the path to `lagrange.exs` and reads it
- **THEN** `lagrange.exs` stays, and `Lagrange.Product.Wiring.findings/1` names that source's file and line

#### Scenario: a domain reached only in test keeps its row {#platform/FR-079/S5}
- **WHEN** a product has an app that depends on `lagrange_model_access`, which reaches `lagrange_observability` only in test
- **THEN** the domains the platform derives for the test environment hold a row for `Lagrange.Observability`, production's hold none, and the product's config writes neither

#### Scenario: prose naming the file is listed and left alone {#platform/FR-079/S6}
- **WHEN** `lagrange_kernel.upgrade` runs on a product whose README, `openspec/config.yaml` and a source comment name `lagrange.exs`
- **THEN** `Lagrange.Product.Wiring.prose_findings/1` names each file and line, `findings/1` is empty, and the README is unchanged

#### Scenario: an upgrade leaves no copied default {#platform/FR-079/S7}
- **WHEN** a product that sets a key to the package's default is upgraded
- **THEN** the key is gone from its config, and a key with another value stays

### Requirement: `platform/FR-080` — a pin bump rewrites the product's old framework names

`mix lagrange.upgrade` across the commit that retires the `axonn` names
SHALL rewrite the product's framework-owned names to their `lagrange`
names: the `services.env` keys, the `axonn_*` variables under
its Ansible tree, the host script variables in its host env files, the
release-commit variable in `mix.exs`, the Caddyfile's framework
variables, and the framework's uppercase names (host variables, accounts,
Caddy names, the release commit and the pin keys) and the `axonn-lima` and
`axonn-molecule-host` instance names in its Ansible `.yml`, `.yaml`, `.j2`
and `.ini` files, inside Jinja expressions that hold braces or quotes. It SHALL leave the generated-app variables (`AXONN_DB_*`,
`AXONN_AI_*`, `AXONN_SECRET_KEY_BASE`, `AXONN_PREVIEW_FRAME_ANCESTORS`), the
escrow keys and a product's own names unchanged, and change nothing on
a product that already holds the new names.

#### Scenario: one upgrade moves the product's copy {#platform/FR-080/S1}
- **WHEN** the kernel's upgrader runs over a product whose `services.env` sets `AXONN_POSTGRES_VERSION` and whose inventory sets `axonn_release_name`
- **THEN** they read `LAGRANGE_POSTGRES_VERSION` and `lagrange_release_name`, and `AXONN_DB_HOST` is unchanged

#### Scenario: a second run changes nothing {#platform/FR-080/S2}
- **WHEN** the upgrader runs again over the rewritten product
- **THEN** no file changes

#### Scenario: uppercase framework names in Ansible move, frozen names stay {#platform/FR-080/S3}
- **WHEN** the upgrader runs over a playbook that reads `AXONN_SERVE_USER`, `AXONN_DB_HOST`, `AXONN_SANDBOX_DB_PASSWORD`, a `regex_findall('(?m)^(AXONN_...')` and a dict literal holding `axonn_release_name`, a `.j2` template and a Molecule file naming `axonn-lima`
- **THEN** the framework names read `LAGRANGE_` and `lagrange_`, the instance is `lagrange-lima`, and `AXONN_DB_HOST` and `AXONN_SANDBOX_DB_PASSWORD` are unchanged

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

### Requirement: `platform/FR-098` — a generator's template is a checked file

A generator's Elixir template SHALL be a file that a parser and the formatter can read. A heredoc holding a module definition SHALL NOT be a template.

#### Scenario: a template in a heredoc {#platform/FR-098/S1}
- **WHEN** a package adds a heredoc that opens `defmodule MyApp`
- **THEN** the gate fails and names the file and line

#### Scenario: a template that doesn't parse {#platform/FR-098/S2}
- **WHEN** a template file has a syntax error
- **THEN** the suite fails and names the file

#### Scenario: output is unchanged {#platform/FR-098/S3}
- **WHEN** a moved generator runs for a named product
- **THEN** its output matches the golden file recorded before the move

### Requirement: `platform/FR-103` — one product name wherever a person sees one

Every product name the platform shows a person or a client (page titles,
the passkey relying-party name, the TOTP issuer, the mail sender name, the
MCP `serverInfo.name` and the admin root's `data-app`) SHALL be the declared
identity name. No config key SHALL hold a second name.

#### Scenario: the declared name shows {#platform/FR-103/S1}
- **WHEN** a product declares identity name "Reelsberry"
- **THEN** the sign-in page title, the passkey prompt, the TOTP issuer and the MCP `serverInfo.name` all read "Reelsberry"

#### Scenario: another declared name shows everywhere {#platform/FR-103/S2}
- **WHEN** a product declares identity name "Axonn"
- **THEN** every surface listed reads "Axonn"

### Requirement: `platform/FR-084` — one table names what a product connects with

The platform SHALL derive a product's database roles, its database names and the
variable of each platform setting from one table keyed by the product's app name.
An extension SHALL contribute the rows of its own settings, and those rows SHALL exist
only in a product that registers that extension.
The starter, the test kit, hosting and the doctor SHALL read their names from that
table. A product that departs from a derived name SHALL declare the departure on
its product definition.

#### Scenario: names derive from the app {#platform/FR-084/S1}
- **WHEN** the table is asked about the app `reelsberry`
- **THEN** it answers the role `reelsberry_app` and the test database `reelsberry_test`, and no row of an extension it does not register

#### Scenario: a declared departure {#platform/FR-084/S2}
- **WHEN** a product declares the role `shop_owner`
- **THEN** the starter, the test kit, hosting and the doctor all answer `shop_owner`

### Requirement: `platform/FR-085` — a package answers its own defaults

A package SHALL answer each key that has a default from its own code. A package
SHALL take its Ash domains from the extensions the product declares. A starter
generated by `lagrange_kernel` SHALL set no key whose value equals a package's
default.

#### Scenario: a product that sets nothing {#platform/FR-085/S1}
- **WHEN** a product sets no engine or kernel key beyond its product and repo
- **THEN** the release boots and a pipeline settles

#### Scenario: an extension brings its domains {#platform/FR-085/S2}
- **WHEN** a product declares the storage extension and no `ash_domains` row for it
- **THEN** the storage domains are registered

### Requirement: `platform/FR-086` — a product starts the platform with one child

A product SHALL start the platform by supervising one child that names its product
definition. That child SHALL run the boot checks and then start everything the platform
runs in the product's tree, in order. A product's own children SHALL be able to start
before or after that child. The child SHALL accept an option for each part a product may
replace or leave out. The platform SHALL answer a product's job configuration without
starting anything.

#### Scenario: the one child {#platform/FR-086/S1}
- **WHEN** a product's supervisor holds the one child and its own endpoint
- **THEN** the repo, the job queue, the platform supervisor, the extensions and the engine are running, and a table a child owns ahead of the platform outlives the job queue

#### Scenario: the old entries are gone {#platform/FR-086/S2}
- **WHEN** a product's `Application` calls the former boot or children functions
- **THEN** `compile --warnings-as-errors` fails and the upgrader's report names the replacement

#### Scenario: a child naming another product {#platform/FR-086/S3}
- **WHEN** the child names a product other than the one `config :lagrange_kernel` holds
- **THEN** the start fails with an error naming both

### Requirement: `platform/FR-087` — a product reads the platform's runtime settings with one call

The platform SHALL give `runtime.exs` one call that reads every platform setting
from the variables the name table lists. That call SHALL work in a release. A
required variable that is absent or blank in production SHALL fail the boot by naming
that variable.

#### Scenario: a release reads its settings {#platform/FR-087/S1}
- **WHEN** a release boots with the table's variables set
- **THEN** the platform's settings hold their values

#### Scenario: a variable is missing {#platform/FR-087/S2}
- **WHEN** a production boot lacks a required variable
- **THEN** the boot fails with an error naming the variable

#### Scenario: a variable holds only whitespace {#platform/FR-087/S3}
- **WHEN** a production boot has a required variable set to whitespace
- **THEN** the boot fails with an error naming the variable, as it does for an absent one

### Requirement: `platform/FR-089` — the size of a product's connection only falls

A product's gate SHALL count the framework keys in its config files against a ceiling
file the product holds. A framework key is a `config` call on an app that holds an API
snapshot, or a key under a product's app whose name is a framework module. The gate
SHALL fail when the count exceeds the ceiling. When the count falls below the ceiling,
the gate SHALL pass and print the lower ceiling to commit, as `testing/FR-293` does.

#### Scenario: a new key {#platform/FR-089/S1}
- **WHEN** a product adds a framework key past its ceiling
- **THEN** the gate fails and names the key

#### Scenario: a count falls {#platform/FR-089/S2}
- **WHEN** a product's count falls below its ceiling
- **THEN** the gate passes and prints the lower ceiling

### Requirement: `platform/FR-090` — an upgrade that left work behind does not pass

`mix lagrange.upgrade` SHALL exit non-zero when an upgrader kept a file it was meant to
remove or could not rewrite a place it was meant to rewrite. It SHALL list each such
place by file and line.

#### Scenario: the upgrader cannot finish {#platform/FR-090/S1}
- **WHEN** an upgrader keeps `lagrange.exs` because a source still names it
- **THEN** the task exits non-zero and names that source

### Requirement: `platform/FR-091` — a graph's contexts may live in the Gatehouse config

The graph configuration SHALL accept contexts as a list or as a path to a file. The
starter SHALL write them as a list.

#### Scenario: inline contexts {#platform/FR-091/S1}
- **WHEN** `.gatehouse.exs` holds the contexts as a list
- **THEN** the graph and the brief read the same contexts a file would give

#### Scenario: a file stays valid {#platform/FR-091/S2}
- **WHEN** `.gatehouse.exs` names a contexts file
- **THEN** the graph and the brief read that file

### Requirement: `platform/FR-102` — a product's definition holds its wiring facts

A product SHALL declare its pipelines, event sinks, participants and payment provider on
its product definition. A package SHALL read them through the definition. The definition
SHALL NOT hold one fact under two names.

#### Scenario: a pipeline declared on the definition {#platform/FR-102/S1}
- **WHEN** a product declares a pipelines module on its definition and sets no key for it
- **THEN** the engine runs that module's pipelines

#### Scenario: an upgrade moves the keys {#platform/FR-102/S2}
- **WHEN** a product that sets `pipelines:` and `product_name` as config is upgraded
- **THEN** the definition holds them, and the keys are gone

### Requirement: `platform/FR-107` — the web kit run as its own project builds outside a product's deps

When `lagrange_web_kit` is the Mix project and runs from a product's
`deps/lagrange` checkout, its build path SHALL be `_build/lagrange_web_kit`
beside the product's `deps`, never a directory inside `deps`. In the Lagrange
workspace its build path SHALL stay the package's own `_build`.

#### Scenario: from a product's deps the kit builds under the product's _build {#platform/FR-107/S1}
- **WHEN** the kit's `mix.exs` is loaded as the project from `<product>/deps/lagrange/packages/lagrange_web_kit` with no `deps` beside the checkout's packages
- **THEN** `Mix.Project.build_path/0` is `<product>/_build/lagrange_web_kit/dev`

#### Scenario: in the workspace the kit builds in its own _build {#platform/FR-107/S2}
- **WHEN** the kit's `mix.exs` is loaded as the project from a checkout that has `deps` beside its packages
- **THEN** `Mix.Project.build_path/0` is the package's `_build/dev`

### Requirement: `platform/FR-106` — a generated app compiles its stylesheet with the Tailwind CLI and serves what it compiled

An app rendered from `LagrangeGen.Base`, on either render, SHALL compile
`assets/css/app.css` with the Tailwind CLI to `priv/static/assets/app.css`,
the path its root layout links. In development a watcher SHALL recompile
it when a source changes, and live reload SHALL pick up the result. The
app's `assets.deploy` alias SHALL compile it minified and, for a live app,
SHALL bundle its script minified, so a publish, which runs that alias,
serves a compiled stylesheet. The app SHALL NOT need the Tailwind browser
build to style a page. A publish SHALL run `assets.deploy` as its own step
after the candidate compiles, and a failed asset build SHALL fail the
publish while the serving version keeps serving. A publish's smoke SHALL
fetch every same-origin stylesheet and script that its first route's page
links, and SHALL fail, naming the path, when one answers other than 200 or
has an empty body.

#### Scenario: the compiled stylesheet is the linked one {#platform/FR-106/S1}
- **WHEN** the base is rendered for `plain` and for `live`
- **THEN** each holds `assets/css/app.css`, a `tailwind` dependency and a `tailwind` profile whose output is `priv/static/assets/app.css`
- **AND** the root layout links `/assets/app.css`

#### Scenario: a utility a template uses is served {#platform/FR-106/S2}
- **WHEN** a generated app whose template uses a utility class runs `mix assets.deploy`
- **THEN** `priv/static/assets/app.css` holds that utility's rule
- **AND** the app serves it at `/assets/app.css`

#### Scenario: development recompiles {#platform/FR-106/S3}
- **WHEN** the base's `config/dev.exs` is read
- **THEN** the endpoint's watchers run the `tailwind` profile with `--watch`
- **AND** live reload watches `priv/static/assets/` stylesheets

#### Scenario: smoke asks for the assets the page links {#platform/FR-106/S4}
- **GIVEN** a candidate whose `/` links `/assets/app.css` and `/assets/js/app.js`
- **WHEN** `/assets/app.css` answers 404 or has an empty body
- **THEN** smoke fails with the path named, and the candidate does not take traffic

#### Scenario: a failed asset build fails the publish {#platform/FR-106/S5}
- **WHEN** the candidate's `mix assets.deploy` exits non-zero
- **THEN** the publish fails at the asset step with the CLI's output, and the serving version keeps serving

### Requirement: `platform/FR-104` — a migration's rollback runs on a real database

A migration's down SHALL run in the transaction mode the migration declares. A migration that keeps its DDL transaction SHALL NOT create an index concurrently.

#### Scenario: the expired-gate index rolls back and forward {#platform/FR-104/S1}
- **GIVEN** the engine's migrations that rekey `engine_gates_open_expiry` have run on a real database
- **WHEN** they roll back
- **THEN** the index stands on `tenant_id` and `expires_at` for open gates, and running the first forward again drops it

### Requirement: `platform/FR-105` — a product does not restate a dependency Lagrange declares

A product's `mix.exs` and `apps/*/mix.exs` SHALL NOT declare a dependency
that a Lagrange package declares for the product's runtime. The
`restated deps` gate step SHALL fail on such a dependency when either side
names it by `git:`, `github:`, `path:` or `override: true`, and SHALL report
it otherwise. Each finding SHALL name the file, the line, the dependency and
each package that declares it, and SHALL say to delete the line and to add
the app to `extra_applications` if the product calls it. A package's
dependency that is `optional: true`, that is limited by `only:` to
environments other than `:prod`, or that is another Lagrange package SHALL
NOT count. `mix lagrange.upgrade` SHALL run the same check against the new
ref's packages before it moves the pin, and SHALL stop with no file written
when the check fails. Once it has moved the pin, it SHALL refresh the
product's `mix.lock` for the dependencies the new ref's packages pin before
it runs the upgraders, and each entry of that lock for a dependency the
product's `mix.exs` files do not declare SHALL take the new ref's `mix.lock`
entry before `mix deps.update lagrange` and again before `mix deps.get`, except an entry that both locks hold from hex and the product's lock holds at a higher version, which SHALL stay (`platform/FR-108/S2`). The kernel's upgrade SHALL add the step to the
product's `precommit` gate.

#### Scenario: a restated pin fails and names the fix {#platform/FR-105/S1}
- **WHEN** an umbrella app's `mix.exs` declares `ex_sandbox` by `github:` and two Lagrange packages declare it
- **THEN** the finding names the file and line, `ex_sandbox`, both packages, the deleted line and `extra_applications`, and it blocks

#### Scenario: a restated hex range is reported {#platform/FR-105/S2}
- **WHEN** the product declares `jason` by a hex range that a Lagrange package also declares by a range
- **THEN** the finding is reported and does not block

#### Scenario: what does not reach the product is the product's {#platform/FR-105/S3}
- **WHEN** the product declares a Lagrange package, a package's test-only dependency, a package's optional dependency and a dependency no package declares
- **THEN** there is no finding

#### Scenario: the bump stops before the pin {#platform/FR-105/S4}
- **WHEN** the new ref's package pins a dependency the product also pins
- **THEN** `mix lagrange.upgrade` exits non-zero, prints the finding, and the product's `mix.exs`, `mix.lock` and sources are unchanged

#### Scenario: the bump gates the product {#platform/FR-105/S5}
- **WHEN** the kernel's upgrade runs on a product whose `.gatehouse.exs` has a `precommit` list
- **THEN** the list ends with the `restated deps` step, and a second run changes nothing

#### Scenario: a pin move refreshes the product's lock {#platform/FR-105/S6}
- **WHEN** the new ref's package pins a dependency at a ref other than the one the product's `mix.lock` holds
- **THEN** `mix lagrange.upgrade` runs `mix deps.get` after `mix deps.update lagrange`, the lock holds the new ref, and the upgraders run against it

#### Scenario: a dependency moved from hex to git keeps its children at Lagrange's versions {#platform/FR-105/S7}
- **WHEN** the new ref's package takes a dependency by `git:` that the product's `mix.lock` holds from hex, and a hex child of it has a newer release than the one the new ref's `mix.lock` holds
- **THEN** after `mix lagrange.upgrade` the product's `mix.lock` holds the dependency from git and the child at the new ref's version

#### Scenario: an undeclared dependency the product holds ahead keeps its version {#platform/FR-105/S8}
- **WHEN** the product's `mix.lock` holds `playwright_ex` 0.15.0 from hex as a child of a dependency it declares, its `mix.exs` files do not declare `playwright_ex`, and the new ref's `mix.lock` holds 0.9.0
- **THEN** after `mix lagrange.upgrade` the product's `mix.lock` still holds 0.15.0 and `mix deps.get` resolves

### Requirement: `platform/FR-130` — a pin bump runs the new ref's task

Once `mix lagrange.upgrade <ref>` has moved the pin and fetched the new ref,
every later step of the bump SHALL run from the task code the new ref ships,
with the old ref as the start of the upgraders' range. When a later step
fails, the task SHALL put `mix.exs`, `mix.lock` and `deps/lagrange` back at
the old ref and exit non-zero. `--json` SHALL print the steps of both runs
as one list.

#### Scenario: a step the new ref adds runs on the first bump {#platform/FR-130/S1}
- **GIVEN** a framework whose new ref's `lagrange.upgrade` adds a step the pinned ref's task lacks
- **WHEN** the product runs `mix lagrange.upgrade <new>` once
- **THEN** that step's result is in the output, and the upgraders ran over the old ref to the new one

#### Scenario: a failure after the hand-off restores the old pin {#platform/FR-130/S2}
- **WHEN** an upgrader fails in the new ref's run
- **THEN** the task exits non-zero, and `mix.exs`, `mix.lock` and `deps/lagrange` hold the old ref

#### Scenario: the bump's JSON holds both runs {#platform/FR-130/S3}
- **WHEN** the task runs with `--json`
- **THEN** stdout is one JSON document whose `steps` start with `pin` and end with `message`

### Requirement: `platform/FR-131` — the gate and the bump read one package set

The `restated deps` gate step and the pre-pin check of `mix lagrange.upgrade`
SHALL take the Lagrange packages from one rule, read at one ref: each
dependency the product's `mix.exs` and `apps/*/mix.exs` declare that is a
package of the framework at that ref, and each package of the framework
those declare, transitively. A package's name outside a dependency
declaration SHALL NOT count. For the same product tree and the same ref,
both SHALL report the same findings. The upgrade's upgrader list and commit
message SHALL take the same set.

#### Scenario: a name in a comment does not add a package {#platform/FR-131/S1}
- **GIVEN** a product that declares `phoenix_live_dashboard`, which only `lagrange_admin_kit` declares, and whose `mix.exs` names `lagrange_admin_kit` in a comment only
- **WHEN** the gate step and the upgrade's pre-check run against the same ref
- **THEN** neither reports `phoenix_live_dashboard`

#### Scenario: a package without the prefix counts on both sides {#platform/FR-131/S2}
- **GIVEN** a product that declares `live_optimistic` and restates by `git:` a dependency only `live_optimistic` declares
- **WHEN** the gate step and the upgrade's pre-check run
- **THEN** both name that line, and both block

#### Scenario: both sides agree on any tree {#platform/FR-131/S3}
- **WHEN** the gate step and the upgrade's pre-check run over a generated product and framework at one ref
- **THEN** their findings are equal

### Requirement: `platform/FR-120` — PubSub refreshes views and nothing else subscribes to it

A module outside the web app's live views and components SHALL NOT
subscribe to a resource's PubSub topic, outside a shrinking allowance that
names each module with a reason. A check SHALL read the source of every
package and product, report each subscription outside that set with its
line, and fail the precommit gate while a finding is not in the allowance.

#### Scenario: a background writer on PubSub is flagged {#platform/FR-120/S1}
- **WHEN** the check reads a `GenServer` that subscribes to `"documents:" <> tenant_id` and recalculates a balance on each message
- **THEN** it reports the module and line, and the gate fails

#### Scenario: a live view's subscription is not a finding {#platform/FR-120/S2}
- **WHEN** the check reads a live view whose rows fold that topic under `platform/FR-020`
- **THEN** it reports nothing for it

### Requirement: `platform/FR-121` — a durable signal listener runs after commit and takes effect once

A signal listener whose `delivery` is the platform's durable delivery SHALL
be enqueued in the emitting transaction with the signal, its path, the
tenant and a reference to the actor. A rolled-back action SHALL leave no
job, and the listener SHALL NOT run before the commit. After the commit the
listener SHALL run with the emitter's tenant and the reloaded actor,
retried as `platform/FR-021` states for effects. The delivery SHALL record
a receipt keyed by the signal id and the listener in the listener's
transaction and SHALL skip a signal it has a receipt for, so a listener
that writes only to the platform's repo takes effect once per signal even
when its job runs twice. Tests SHALL capture the job as `platform/FR-022`
states.

#### Scenario: a rolled-back posting triggers no recalculation {#platform/FR-121/S1}
- **GIVEN** a listener `recalculate` on `:document_posted` with the durable delivery
- **WHEN** a posting emits the signal and its transaction rolls back
- **THEN** no job is recorded and `recalculate` never runs

#### Scenario: a repeated job takes effect once {#platform/FR-121/S2}
- **GIVEN** a posting committed and `recalculate` committed its write for that signal
- **WHEN** the job runs again because the node stopped before the job completed
- **THEN** the delivery finds the receipt, `recalculate` writes nothing, and the job completes

#### Scenario: a failed listener leaves no receipt {#platform/FR-121/S3}
- **WHEN** `recalculate` raises and its transaction rolls back
- **THEN** no receipt is recorded, and the next attempt runs the listener under the same tenant and actor

### Requirement: `platform/FR-122` — each signal listener's commit point is listed and checked

`mix lagrange.signals` SHALL list every signal listener with its emitting
resource, its own domain, its delivery and its commit point: the same
commit for an inline delivery, after commit for the durable delivery. A
listener with the inline delivery whose resource belongs to a domain other
than the emitter's SHALL be reported by the check, which SHALL fail the
precommit gate outside a shrinking allowance.

#### Scenario: an inline listener in another domain is refused {#platform/FR-122/S1}
- **WHEN** a ledger resource in the `Ledgers` domain declares an inline listener on a signal a `Sales` resource emits
- **THEN** the check reports the listener and the two domains, and the gate fails

#### Scenario: the same listener with the durable delivery passes {#platform/FR-122/S2}
- **WHEN** the listener changes to the durable delivery
- **THEN** the check reports nothing and the listing shows it after commit

### Requirement: `platform/FR-126` — an outbox key is unique per tenant

An outbox entry SHALL be unique by its effect, its key and its tenant. Two
tenants that record the same effect with the same key SHALL each get an
entry and a run. A tenant that records the same effect and key twice SHALL
get one entry, as today. A platform entry with no tenant SHALL stay unique
by effect and key.

#### Scenario: two tenants with one key both run {#platform/FR-126/S1}
- **WHEN** tenants A and B each record `send_month_report` with the key `2026-10`
- **THEN** two entries are recorded and the effect runs once for each tenant

#### Scenario: one tenant repeats a key {#platform/FR-126/S2}
- **WHEN** tenant A records `send_month_report` with the key `2026-10` again
- **THEN** the second record answers `:duplicate` and the effect does not run again

### Requirement: `platform/FR-140` - an outbox key counts as recorded only in its own tenant

`Lagrange.Outbox` SHALL answer whether an effect's key is recorded for
one tenant: the check SHALL take the tenant and SHALL answer true only
for a row of that effect, key and tenant. A check of a tenant-scoped
effect without a tenant SHALL raise naming the effect. The effects
callback and the effects test kit SHALL pass the tenant they run under.

#### Scenario: the same key in another tenant {#platform/FR-140/S1}
- **GIVEN** effect `invite_mail` recorded with key `k1` in tenant A
- **WHEN** the outbox is asked whether `invite_mail` with key `k1` is recorded in tenant B
- **THEN** it answers false

#### Scenario: no tenant for a tenant effect {#platform/FR-140/S2}
- **WHEN** the outbox is asked about a tenant-scoped effect without a tenant
- **THEN** it raises naming the effect, and answers nothing

### Requirement: `platform/FR-099` — events and tasks are part of the surface

A package's snapshot SHALL hold its telemetry events and its product-facing mix tasks. Removing one SHALL need the same breaking entry as removing a function.

#### Scenario: a removed event {#platform/FR-099/S1}
- **WHEN** a package stops declaring an event and its changelog has no breaking entry
- **THEN** the gate fails and names the event

#### Scenario: a renamed task {#platform/FR-099/S2}
- **WHEN** a product-facing task's name changes without a breaking entry
- **THEN** the gate fails and names the task

### Requirement: `platform/FR-100` — an upgrade shows its impact before it runs

`mix lagrange.upgrade` with a dry-run option SHALL list each row the target commit drops that this product names, with the files naming it and whether an upgrader covers it. It SHALL change no file.

#### Scenario: a dropped function {#platform/FR-100/S1}
- **WHEN** the target drops a function the product calls in two files, with no upgrader
- **THEN** the output names the function and the two files, says no upgrader covers it, and no file changed

### Requirement: `platform/FR-101` — a published row leaves with notice

A published row SHALL leave only when an upgrader rewrites its callers or when it has carried a deprecation for at least 30 days and its `Removed after` date, when it names one, has passed: the window opens at the later of the two.

#### Scenario: an abrupt removal {#platform/FR-101/S1}
- **WHEN** a row is removed with no upgrader and no 30-day-old deprecation
- **THEN** the gate fails and names the row

#### Scenario: an upgrader covers it {#platform/FR-101/S2}
- **WHEN** a row is removed and an upgrader names it
- **THEN** the gate passes

#### Scenario: the later of 30 days and the `Removed after` date {#platform/FR-101/S3}
- **GIVEN** row A deprecated on 2026-10-20 naming `Removed after 2026-10-25`, where the 30 days end later, and row B deprecated on 2026-09-01 naming `Removed after 2026-12-31`, where the date ends later, each removed with no upgrader
- **WHEN** the gate runs on 2026-11-05, on 2026-11-19 and on 2027-01-01
- **THEN** on 2026-11-05 it fails naming A and B, on 2026-11-19 it passes A and fails naming B, and on 2027-01-01 it passes both

### Requirement: `platform/FR-156` - a package-wide breaking entry covers only the rows its own commit dropped

A `<package>/*` entry under `### Breaking` SHALL name only the rows that
the commit adding the entry dropped from that package's snapshot. A row
dropped by any later commit in the same version SHALL need its own
breaking entry, and the check SHALL name it.

#### Scenario: a later drop under the wildcard {#platform/FR-156/S1}
- **GIVEN** a fixture package whose `CHANGELOG.md` holds a `<package>/*` entry added by commit C, which dropped rows R1 and R2, and a later commit dropping row R3
- **WHEN** `mix gatehouse.api` runs
- **THEN** it passes R1 and R2, fails on R3 and names it

#### Scenario: the wildcard's own commit {#platform/FR-156/S2}
- **GIVEN** the fixture package at commit C
- **WHEN** `mix gatehouse.api` runs
- **THEN** it passes

### Requirement: `platform/FR-217` - a base template comment speaks to the application's editor

`mix lagrange_gen.check_comments` SHALL fail on each comment under
`lagrange_gen`'s `priv/base`, or under `--root`, that matches
`materializ` or `scaffold` without regard to case, matches a `--forbid`
pattern, or repeats a line of at least 30 characters from the `--guide`
file, printing `path:line: comment`. It SHALL read `#` lines in Elixir,
YAML, TOML and shell files, `<%# %>` and `<%!-- --%>` anywhere, and `//`
lines in JavaScript and TypeScript. Lagrange's precommit SHALL run it.

#### Scenario: a comment about the generator {#platform/FR-217/S1}
- **WHEN** a file under `priv/base` holds `# materialized by the generator`
- **THEN** the task fails printing that file, line and comment

#### Scenario: a product's own pattern and guide {#platform/FR-217/S2}
- **GIVEN** a root whose `.ex` file holds `# See Shop.Builder` and a comment repeating a 40-character line of `guide.md`
- **WHEN** the task runs with `--forbid 'Shop\.'` and `--guide guide.md`
- **THEN** it fails printing both comments

#### Scenario: a rule for the application passes {#platform/FR-217/S3}
- **WHEN** every comment under the root states a rule for the generated application
- **THEN** the task passes

### Requirement: `platform/FR-234` - the probe's row for another owner carries nothing of the probe's own

When the probe makes a row of another visitor, account or organization
to aim an update or delete at, that row SHALL carry none of the probe's
own ownership values: not its `visitor_id`, `user_id`,
`organization_id`, nor a `sample_of` naming one of its rows. An
operation that refuses another owner's row SHALL produce no finding for
that check.

#### Scenario: a visitor row that follows the account {#platform/FR-234/S1}
- **GIVEN** an application with accounts and a visitor-scoped resource whose rows follow the account, with one row of the probe's signed-in visitor
- **WHEN** the probe makes another visitor's row of it
- **THEN** the row's `visitor_id` and `user_id` differ from the probe's, and its `sample_of` is empty

#### Scenario: a correct update is not a finding {#platform/FR-234/S2}
- **GIVEN** the resource of S1 and an update operation whose policy admits only the row's own visitor or account
- **WHEN** the probe reports that operation
- **THEN** no finding names another visitor or another account

#### Scenario: a real leak is still found {#platform/FR-234/S3}
- **GIVEN** the resource of S1 and an update operation with no ownership check
- **WHEN** the probe reports that operation
- **THEN** one finding names another visitor's row as changed

### Requirement: `platform/FR-235` - a signed-in probe has a visitor row of its own to change

When the probe signs in to an application with accounts and a
visitor-scoped resource has no row of the probe's visitor, the probe
SHALL make one before it looks for that resource's update or delete
form.

#### Scenario: an empty visitor resource with accounts {#platform/FR-235/S1}
- **GIVEN** an application with accounts and a visitor-scoped resource with no rows
- **WHEN** the probe reports its update operation
- **THEN** the report shows the update submitted on the probe's own row, and no finding says the form was not found

### Requirement: `platform/FR-236` - a relation is aimed only at a row its owner may not read

When the probe fills a form's relation control with another owner's row
and expects a refusal, it SHALL use only a row the probe's signed-in
owner may not read. A related row the owner may read SHALL NOT be
reported as a cross-owner write. When every other owner's row is
readable, the probe SHALL report the relation as not probed, with that
reason.

#### Scenario: an order on another seller's public item {#platform/FR-236/S1}
- **GIVEN** an order form with an item control, and items anyone may read, one of them another account's
- **WHEN** the probe reports the order operation
- **THEN** no finding names the other account's item, and the report says the item relation was not probed because every other owner's row is readable

#### Scenario: a private item is still tried {#platform/FR-236/S2}
- **GIVEN** the order form of S1, and items only their own account may read
- **WHEN** the probe reports the order operation
- **THEN** the probe submits the order with another account's item and expects a refusal

### Requirement: `platform/FR-237` - the account claim and the role matrix follow the plan

When the generator wires accounts into an application, the claim SHALL
name exactly the plan's entities that follow their visitor into an
account, and the role matrix SHALL hold exactly the plan's roles and
organization-scoped operations, whenever the file is still what the
generator wrote. A file a person edited SHALL be kept as they left it,
and the generator SHALL name it and what the plan now wants.

#### Scenario: an entity rescoped to its organization leaves the claim {#platform/FR-237/S1}
- **GIVEN** an application whose unedited claim names `Task`, and a plan that now scopes `Task` to the organization
- **WHEN** the accounts wiring is applied
- **THEN** the claim names no `Task`

#### Scenario: a new role reaches the matrix {#platform/FR-237/S2}
- **GIVEN** an application with organizations and an unedited role matrix, and a plan that adds the role `viewer`
- **WHEN** the accounts wiring is applied
- **THEN** the matrix holds `viewer` with the plan's operations

#### Scenario: an edited claim is kept {#platform/FR-237/S3}
- **GIVEN** an application whose claim a person edited, and a plan that changes which entities follow the account
- **WHEN** the accounts wiring is applied
- **THEN** the claim is byte for byte as the person left it, and a notice names its path and the plan's entities

### Requirement: `platform/FR-238` - applying a plan rewires accounts

When `mix lagrange_gen.gen.plan` applies a plan with accounts, it SHALL
apply the account wiring again from that plan, and its report SHALL list
every file the wiring changed. A plan that changes no scope or role
SHALL change no account file.

#### Scenario: an entity moved to its organization is neither seeded nor claimed {#platform/FR-238/S1}
- **GIVEN** a generated application with accounts whose `Task` follows the account
- **WHEN** `mix lagrange_gen.gen.plan` applies a plan that scopes `Task` to the organization
- **THEN** the claim names no `Task`, the design seeds create no task, and both files are in the task's list of changed files

#### Scenario: an unchanged plan changes no account file {#platform/FR-238/S2}
- **GIVEN** the application of S1
- **WHEN** `mix lagrange_gen.gen.plan` applies its own plan again
- **THEN** no file under `lib/<app>/accounts/` changes

### Requirement: `platform/FR-248` - attribute multitenancy carries the derived policy

A resource whose Ash multitenancy is the attribute strategy SHALL carry the
policy of `platform/FR-078` on its multitenancy attribute, whether or not it
declares `tenant_content`, unless it declares `isolated?(false)` or opts out
of the platform policy. A product SHALL opt out, with one documented config
key, every resource whose policy would come from its attribute multitenancy
alone, and a resource SHALL opt out with one documented declaration that
carries a reason; a declaration without a reason SHALL fail compilation. An
opted-out resource SHALL carry neither the policy nor the change and
preparation that set `lagrange.tenant`, and its table SHALL be left out of
the tables the switch and the coverage check read. A resource whose
`tenant_content` key and multitenancy attribute differ SHALL fail
compilation, naming both. The tables the switch enforces and the coverage
check of `testing/FR-304` reads SHALL include every table that carries the
policy among the configured domains. The derived policy SHALL be composed so
that, beside any other policy on its table, it can only narrow the rows that
policy admits; on a table with no other policy it SHALL admit exactly the
current tenant's rows. Turning the switch off SHALL disable row-level
security only on a table whose policies are all the platform's; a table that
carries any other policy SHALL keep its row-level security flags, and the
command SHALL name it.

#### Scenario: a policy without tenant content {#platform/FR-248/S1}
- **WHEN** a resource with attribute multitenancy on `tenant_id` and no `tenant_content` is compiled and `mix ash.codegen` runs
- **THEN** the migration creates its policy on `tenant_id`

#### Scenario: the switch enforces it {#platform/FR-248/S2}
- **GIVEN** the table of S1 migrated, with a row of tenant A and a row of tenant B
- **WHEN** the switch is applied on and a raw query in tenant A's transaction selects tenant B's row
- **THEN** the table enforces row-level security and no row is returned
- **AND** the coverage check names the table neither missing nor unmigrated

#### Scenario: opting out keeps the table without a policy {#platform/FR-248/S3}
- **WHEN** a resource with attribute multitenancy declares `isolated?(false)` and no `tenant_content`
- **THEN** no policy is derived for it, and the switch leaves its table alone

#### Scenario: two tenant attributes fail the build {#platform/FR-248/S4}
- **WHEN** a resource declares `tenant_content` on `owner_ref` and attribute multitenancy on `tenant_id`
- **THEN** compilation fails naming the resource, `owner_ref` and `tenant_id`

#### Scenario: a product opts out {#platform/FR-248/S5}
- **GIVEN** a product with the opt-out key set and a resource with attribute multitenancy on `tenant_id`
- **WHEN** the resource is compiled, `mix ash.codegen --check` runs and one create action runs in a transaction
- **THEN** the resource carries no `lagrange_tenant_policy` statement and no tenant-setting change or preparation, codegen reports no drift, the action issues no `set_config` query for `lagrange.tenant`, and `tables/0` omits the table

#### Scenario: a resource opts out with a reason {#platform/FR-248/S6}
- **WHEN** one resource declares the resource opt-out with a reason and another declares it without one
- **THEN** the first compiles with no derived policy, change or preparation, and the second fails compilation naming the resource and the missing reason

#### Scenario: beside a product policy it only narrows {#platform/FR-248/S7}
- **GIVEN** a table with a product's own permissive policy on `tenant_id` reading `app.tenant_id`, the derived policy, row-level security enabled and forced, and one row of tenant A and one of tenant B
- **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A and `app.tenant_id` set to B, and again with both set to A
- **THEN** the first returns no row and the second returns only tenant A's row

#### Scenario: alone it admits the current tenant {#platform/FR-248/S8}
- **GIVEN** the table of S7 without the product's policy
- **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A
- **THEN** it returns only tenant A's row

#### Scenario: the disable paths keep a product's barrier {#platform/FR-248/S9}
- **GIVEN** the table of S7 and a table carrying only the derived policy, both with row-level security enabled and forced, and the switch off
- **WHEN** `mix lagrange.rls --disable`, `mix lagrange.migrate` and the release migrate each run
- **THEN** after each, the first table still has `relrowsecurity` and `relforcerowsecurity` true and the command's output names it, and the second has both false

### Requirement: `platform/FR-255` - an incubating package is its product's tier and names no product module

`ops/layers.exs` MAY hold `incubating: %{"packages/NAME" => PRODUCT_KEY}`.
A file under a listed directory SHALL be owned by the layer and key the
declaration gives it, which SHALL be the named product's (`platform/FR-044`);
a listed directory that the product's rows do not cover SHALL be reported.
A reference from such a file to a module defined by any other file of its
own product, or of another product, SHALL be a violation naming the file
and the module, of kind `:incubating` for its own product and `:sideways`
for another. A reference to a public module of another incubating package
of the same product SHALL NOT be a violation. The `layers` gate SHALL
also report a listed directory that has no `mix.exs` or no `test`
directory. A product file MAY name a public or extension module of an
incubating package (`platform/FR-060`). Removing a row from `incubating:`
and listing the directory under `capability` SHALL change no violation
count when no file of the package changed.

#### Scenario: an incubating file naming a product module is a violation {#platform/FR-255/S1}
- **GIVEN** product `shop` with a listed incubating directory and one product module outside it
- **WHEN** a file of the directory names the product module, and another names a public module of a second incubating directory of `shop`
- **THEN** the layer check reports one `:incubating` violation, naming the first file and the module

#### Scenario: a product file naming the incubating package passes {#platform/FR-255/S2}
- **WHEN** a file of product `shop` outside the directory names a public module and an internal module of the incubating package
- **THEN** the layer check reports only a `:private` violation for the internal one

#### Scenario: a directory that is not a tested Mix project is reported {#platform/FR-255/S3}
- **GIVEN** three listed directories: one with `mix.exs` and `test`, one with no `test`, one with no `mix.exs`
- **WHEN** the `layers` gate runs
- **THEN** it reports the second and the third, naming each directory and what is missing, and not the first

#### Scenario: moving to a capability changes only the declaration {#platform/FR-255/S4}
- **GIVEN** an incubating package whose files name no product module
- **WHEN** its row moves from `incubating:` to `capability` with no file changed
- **THEN** the layer check reports the same violation count, and a product file naming its public module still passes

### Requirement: `platform/FR-249` - an Ash read of a tenant table runs in its tenant's transaction

With the switch of `platform/FR-078` on, an Ash read, aggregate or existence
check of a resource carrying the derived policy, run for a tenant outside a
transaction, SHALL run each of its queries in a transaction whose
`lagrange.tenant` is that tenant, and SHALL return what it returns with the
switch off. Inside an open transaction the read SHALL set its tenant for
that transaction. With the switch off such a read SHALL open no
transaction. A read with no tenant SHALL set none.

#### Scenario: a screen's read sees its tenant's rows {#platform/FR-249/S1}
- **GIVEN** the switch on, and rows of tenant A and tenant B
- **WHEN** a code interface read runs for tenant A outside any transaction
- **THEN** it returns tenant A's rows and none of tenant B's
- **AND** no warning that the read ran outside a transaction is logged

#### Scenario: counts and existence see their tenant's rows {#platform/FR-249/S2}
- **GIVEN** the rows of S1
- **WHEN** `Ash.count`, an `Ash.aggregate` sum and `Ash.exists?` run for tenant A outside a transaction, and a read for tenant A loads an aggregate over a tenant child
- **THEN** each answers over tenant A's rows only, the same as with the switch off

#### Scenario: a search pages through its tenant's rows {#platform/FR-249/S3}
- **GIVEN** the switch on and more matching rows of tenant A than one page holds
- **WHEN** a read for tenant A filters by text, pages by keyset, and is streamed
- **THEN** the pages together hold every matching row of tenant A once and no row of tenant B

#### Scenario: a tenant job reads its tenant's rows {#platform/FR-249/S4}
- **WHEN** a tenant worker job for tenant A reads the resource in its scoped perform, outside a transaction, with the switch on
- **THEN** it reads tenant A's rows

#### Scenario: with the switch off a read opens no transaction {#platform/FR-249/S5}
- **WHEN** the switch is off and the read of S1 runs
- **THEN** the repo issues the read's query and no `BEGIN`

#### Scenario: the tenant ends with the read {#platform/FR-249/S6}
- **WHEN** the read of S1 returns and the same process then reads `current_setting('lagrange.tenant', true)` on a fresh checkout outside a transaction
- **THEN** it reads NULL or an empty string

### Requirement: `platform/FR-246` - a suspended tenant gets a read-only scope on request

`Lagrange.Scope.for_tenant/2`, and the constructors that call it, SHALL
take an `access:` option, `:write` by default. With `access: :read` they
SHALL return `{:ok, scope}` for an active or a suspended tenant, and the
scope SHALL say it is read-only. A provisioning or offboarding tenant
SHALL get the same error as without the option.

A create, update or destroy action run under a read-only scope SHALL be
refused before it touches a row, with an error that names the tenant and
its state, so a product can tell its person why. A read action under it
SHALL return the tenant's rows as under a write scope.

#### Scenario: a suspended tenant reads through a read-only scope {#platform/FR-246/S1}
- **GIVEN** a tenant with one row of a tenant-scoped resource, then suspended
- **WHEN** `Lagrange.Scope.for_tenant(tenant_id, access: :read)` is called and the resource is read with that scope
- **THEN** the call returns `{:ok, scope}` whose `tenant_id/1` is the tenant's id
- **AND** the read returns that row

#### Scenario: a write under a read-only scope is refused {#platform/FR-246/S2}
- **GIVEN** the read-only scope of S1
- **WHEN** a create and an update of the resource run with that scope
- **THEN** both are refused with an error naming the tenant and `:suspended`
- **AND** the table holds the same rows as before

#### Scenario: the option opens no other state {#platform/FR-246/S3}
- **WHEN** `Lagrange.Scope.for_tenant/2` is called with `access: :read` for an offboarding tenant, and without it for a suspended tenant
- **THEN** the first returns `{:error, :tenant_offboarding}` and the second `{:error, :tenant_suspended}`

### Requirement: `platform/FR-270` - a fetching step of `mix lagrange.upgrade` ends at a deadline and says what hung

`mix lagrange.upgrade` SHALL run its `deps.update` and `deps.get` steps under a deadline, default 600 seconds, set by `--step-timeout SECONDS` (0 disables), kill the step's whole process tree when it is reached, and report the step as failed with the step's name, the deadline and `git or network`; the task's restore after a failed step SHALL still run. A step's git and Hex fetches SHALL never wait on a credential prompt. See design D3.

#### Scenario: a stalled fetch ends at the deadline {#platform/FR-270/S1}
- **WHEN** `deps.update` produces no exit within `--step-timeout`
- **THEN** the step is failed, its output names `deps.update`, the deadline and `git or network`, no process of the step remains, and `mix.exs`, `mix.lock` and `deps/lagrange` are restored

#### Scenario: a zero timeout waits as before {#platform/FR-270/S2}
- **WHEN** `--step-timeout 0` is given and a step takes longer than the default
- **THEN** the step runs to its own exit

#### Scenario: a missing credential fails at once {#platform/FR-270/S3}
- **WHEN** a fetch reaches a remote that asks for a username
- **THEN** the step fails with git's error and does not wait

### Requirement: `platform/FR-271` - a product's root pin follows `LAGRANGE_PATH`

A product's root `mix.exs` SHALL declare its Lagrange dependency as
`{:lagrange, lagrange_source(git: URL, ref: REF)}`, beside `lagrange/1`,
where the private function `lagrange_source/1` SHALL return a `path:`
dependency on `LAGRANGE_PATH` when the variable is set and the given
`git:` pin otherwise, each with `manager: :make, app: false, compile:
false`. With `LAGRANGE_PATH` set, `mix deps.get` SHALL leave `mix.lock`
byte for byte unchanged and no Mix command SHALL read `deps/lagrange`.
`lagrange_kernel.upgrade` SHALL rewrite a literal `{:lagrange, git: ...,
ref: ...}` entry of the root `mix.exs` into that form, keeping its URL and
ref, and `Lagrange.Product.Wiring.findings/1` SHALL name a literal entry
by file and line. `mix lagrange.upgrade <ref>` SHALL read and move the
ref inside that form and leave the function unchanged.

#### Scenario: a local kit checkout builds with no lock mismatch {#platform/FR-271/S1}
- **GIVEN** a fixture product whose root pin is in the `lagrange_source/1` form, pinned to commit A of a fixture framework, and `LAGRANGE_PATH` naming a clone of that framework at commit B, with no `deps/lagrange`
- **WHEN** `mix deps.get` and then `mix deps.loadpaths` run in the product
- **THEN** both exit 0, `mix.lock` is byte for byte what it was, and `deps/lagrange` does not exist

#### Scenario: without the variable the pin is the git dependency {#platform/FR-271/S2}
- **GIVEN** the product of S1 with `LAGRANGE_PATH` unset
- **WHEN** `mix deps.get` runs
- **THEN** `deps/lagrange` is checked out at commit A and `mix.lock` names the URL and A

#### Scenario: the upgrade rewrites a literal pin {#platform/FR-271/S3}
- **GIVEN** a product whose root `mix.exs` holds `{:lagrange, git: URL, ref: A, manager: :make, app: false, compile: false}`
- **WHEN** `lagrange_kernel.upgrade` runs
- **THEN** the entry reads `{:lagrange, lagrange_source(git: URL, ref: A)}`, the file defines `lagrange_source/1` once, and a second run changes nothing

#### Scenario: a literal pin is named {#platform/FR-271/S4}
- **GIVEN** the product of S3 before the upgrade
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names `mix.exs` and the line of the literal entry, and after the upgrade it names nothing for that entry

#### Scenario: the pin command reads and bumps the new form {#platform/FR-271/S5}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: URL, ref: A)}`, with `LAGRANGE_PATH` unset, and a pushed commit B of the fixture remote
- **WHEN** `mix lagrange.upgrade B` runs
- **THEN** the entry reads `{:lagrange, lagrange_source(git: URL, ref: B)}`, `lagrange_source/1` is unchanged, and `mix.lock` names B

### Requirement: `platform/FR-272` - a pin bump moves only to a pushed ref and writes only its own checkout

Before it writes any file, `mix lagrange.upgrade <ref>` SHALL refuse a
ref that no branch or tag of the pin's `git:` URL holds, exiting non-zero
with a message naming the URL, the ref and the push that would publish
it, and SHALL refuse the same way, naming the error, when the URL cannot
be read. Before its first fetching step, it SHALL replace a `deps` or
`_build` of the product's checkout that is a symbolic link by a copy of
the directory the link resolves to, and SHALL leave that directory
unchanged; `--dry-run` SHALL report the replacement and make none.

#### Scenario: an unpushed ref is refused before anything changes {#platform/FR-272/S1}
- **GIVEN** a fixture product pinned to commit A of a bare fixture remote, and `LAGRANGE_PATH` naming a clone of it holding commit C on a local branch that the remote lacks
- **WHEN** `mix lagrange.upgrade C` runs
- **THEN** it exits non-zero naming the remote's URL, C and `git push`, and `mix.exs`, `mix.lock` and `deps/` are unchanged

#### Scenario: a pushed ref passes the check {#platform/FR-272/S2}
- **GIVEN** the product of S1 after C is pushed to a branch of the remote
- **WHEN** `mix lagrange.upgrade C` runs
- **THEN** the pin names C and the check printed no refusal

#### Scenario: an unreachable remote is refused with its error {#platform/FR-272/S3}
- **GIVEN** the product of S1 with its pin's URL naming a path that does not exist
- **WHEN** `mix lagrange.upgrade A` runs
- **THEN** it exits non-zero naming the URL and git's error, and no file changed

#### Scenario: a linked deps is copied before the fetch {#platform/FR-272/S4}
- **GIVEN** a product worktree whose `deps` and `_build` are symbolic links to the main checkout's, and a pushed ref C whose packages pin another dependency version than the main checkout's lock
- **WHEN** `mix lagrange.upgrade C` runs in the worktree
- **THEN** the worktree's `deps` and `_build` are directories of its own, the main checkout's `deps`, `_build` and `mix.lock` are byte for byte what they were, and the worktree's lock names the new version

### Requirement: `platform/FR-220` - the shipped plugin names no external loop

The files `gatehouse_openspec` ships as its Claude Code plugin and its
usage rules SHALL name only the loop the platform runs, `mix
lagrange.loop`, and SHALL ship no adapter for another loop runner.

#### Scenario: no pawl in the shipped plugin {#platform/FR-220/S1}
- **GIVEN** the files under `gatehouse_openspec`'s `.claude-plugin/`, `priv/claude_plugin/`, `usage-rules.md` and `usage-rules/`, and the root `.claude-plugin/marketplace.json`
- **WHEN** the plugin test reads them
- **THEN** no file is under a `pawl/` directory and no line names pawl, case-insensitive

#### Scenario: the usage rules name the platform's loop {#platform/FR-220/S2}
- **GIVEN** `gatehouse_openspec`'s `usage-rules.md`
- **WHEN** the plugin test reads it
- **THEN** it names `mix lagrange.loop` and no file path under `priv/` that does not exist

### Requirement: `platform/FR-335` - a product declares its toolchain in mise.toml

`mix lagrange_gen.install` and `mix lagrange_gen.new` SHALL write the product's `mise.toml` with the `[tools]` pins of the resolved Lagrange's `mise.toml`, `jq` among them, and a `setup` task that runs `mise install` then `mix setup`. `mix lagrange.upgrade` SHALL move those pins to the new ref's and SHALL keep every tool the product added itself.

#### Scenario: a fresh clone gets every tool from one command {#platform/FR-335/S1}
- **GIVEN** a product installed with `mix lagrange_gen.install`, cloned on a machine with mise and no Erlang, Elixir, node, `jq` or `openspec`
- **WHEN** the person runs `mise run setup`
- **THEN** each of those tools is installed at the resolved Lagrange's pin before `mix setup` starts

#### Scenario: an upgrade keeps the product's own tools {#platform/FR-335/S2}
- **GIVEN** a product `mise.toml` that pins one tool Lagrange does not pin
- **WHEN** `mix lagrange.upgrade REF` moves the pin to a ref whose `mise.toml` pins a newer Elixir
- **THEN** the product's `mise.toml` pins the newer Elixir and still pins its own tool

### Requirement: `platform/FR-336` - mix setup prepares a fresh clone and reports every gap

A product's `mix setup` SHALL run, in order: `deps.get`, the product's compose services, `ecto.setup` for each repo it configures, `lagrange.loop setup` when it depends on `lagrange_loop`, the schema link and the git hooks, the harness step, and the gate's preflight. Each step SHALL check before it acts. A failed step SHALL be named with its fix while the next step still runs, and the run SHALL then exit non-zero. A second run on a prepared checkout SHALL change nothing.

#### Scenario: a second run changes nothing {#platform/FR-336/S1}
- **GIVEN** a checkout on which `mix setup` has passed
- **WHEN** the person runs `mix setup` again
- **THEN** every step reports `ok`, no file or database changes, and it exits 0

#### Scenario: a missing Docker is one named gap {#platform/FR-336/S2}
- **GIVEN** a fresh clone on a machine without Docker
- **WHEN** the person runs `mix setup`
- **THEN** the compose and loop steps fail naming the Docker install and `LAGRANGE_LOOP_DATABASE_URL`, the schema, hooks and harness steps still run, and the run exits non-zero

### Requirement: `platform/FR-311` — a drawn form binds to an operation on request

`mix lagrange_gen.bind.operation OPERATION --template PATH [--form N]` SHALL bind the named form of a drawn template to an existing operation. It SHALL change only the form's submit target, the names of the inputs it matches to the operation's fields, and a hidden row-id input when an update or a delete needs one. It SHALL add the place where the refusal sentences show. Every other byte of the template SHALL stay as it was. An input or field it cannot match SHALL be reported with its line and left in place. It SHALL write the operation's test (`lagrange_gen.gen.operation`'s test) against the drawn page. A template with several forms and no `--form` SHALL bind nothing and list the forms with their lines.

#### Scenario: a drawn task form submits the operation {#platform/FR-311/S1}

- **WHEN** a drawn template has one form with a "Title" input, and `bind.operation create_task --template PATH` runs
- **THEN** the form submits `create_task`, its input is named after the operation's `title` field, and the operation's test passes against the page

#### Scenario: nothing else in the template changes {#platform/FR-311/S2}

- **WHEN** the bind runs on a template with classes, tabs and copy around the form
- **THEN** every byte outside the form's opening tag, its inputs' names and the added hidden input and error place is unchanged

#### Scenario: an unmatched input is reported, not removed {#platform/FR-311/S3}

- **WHEN** the drawn form has an input "Colour" that no field of the operation matches
- **THEN** the input stays, and the bind reports it with its line

### Requirement: `platform/FR-312` — a drawn sign-in or sign-up page binds to the accounts

`mix lagrange_gen.bind.accounts --template PATH` SHALL bind each form of the template that holds an email and a password input: a form with nothing else required to `/sign-in`, and a form with more fields or a password confirmation to `/sign-up`. Each extra field SHALL be accepted by the register action, and SHALL be added to the user resource with its migration when the resource lacks it. The accounts' refusal messages SHALL show in the form's error place. Tabs, layout and copy SHALL stay as drawn.

#### Scenario: drawn tabs bind both forms {#platform/FR-312/S1}

- **WHEN** a drawn sign-in page has a sign-in tab with email and password inputs, and a sign-up tab that adds "Name"
- **THEN** the first form posts to `/sign-in`, the second to `/sign-up`, and a person can sign up with a name and then sign in

#### Scenario: a wrong password shows on the drawn page {#platform/FR-312/S2}

- **WHEN** a person signs in with a wrong password on the bound page
- **THEN** the drawn page shows the accounts' refusal, with the email kept

### Requirement: `platform/FR-313` — a probe finding says its rule and its fix

Each finding of the probe that runs inside a generated application SHALL carry a stable rule id and a one-line fix. `lagrange_app`'s usage rules SHALL list every rule with its fix, together with the helpers that a generated application's acceptance tests use. A rule with no row in the usage rules SHALL fail `lagrange_app`'s suite.

Evidence: [2026-11-27-bind-drawn-pages-to-the-generated-backend](../../changes/archive/2026-11-27-bind-drawn-pages-to-the-generated-backend/proposal.md). Axonn run `01a1eeea`, 2026-11-19. The coder read the probe's source in five slices and the test library's source to learn why a finding fired.

#### Scenario: a finding names its rule and fix {#platform/FR-313/S1}

- **WHEN** the probe finds a form whose input is named `id`
- **THEN** the finding carries its rule id and a fix line naming the input to rename

#### Scenario: every rule is documented {#platform/FR-313/S2}

- **WHEN** a rule is added to the probe without a row in the usage rules
- **THEN** `lagrange_app`'s suite fails, naming the rule

### Requirement: `platform/FR-289` - an organization connects only the providers the product declares, and stubs never in production

An organization SHALL be able to create a connection only to a provider the
product declares, for the direction that provider is declared for. A
provider the product marks as a stub SHALL be offered and usable in
development and test, and SHALL be neither offered nor usable in a
production release, where an existing connection to it SHALL refuse to
deliver.

#### Scenario: an undeclared provider is refused {#platform/FR-289/S1}
- **WHEN** an owner creates a connection to provider `:nowhere`, which the product does not declare
- **THEN** the creation is refused, naming the provider

#### Scenario: a stub is hidden in production {#platform/FR-289/S2}
- **GIVEN** a product that declares stub provider `:fake_sms`
- **WHEN** the providers offered for `:sms` are listed in a production release, and a connection to `:fake_sms` is asked to deliver there
- **THEN** `:fake_sms` is not listed and the delivery is refused as permanent

### Requirement: `platform/FR-290` - a connection is used only after its provider's check passes

A new connection SHALL be a draft and SHALL NOT deliver. Activating it, or
resuming a paused one, SHALL first run the provider's check with the stored
settings and credentials, and SHALL leave the connection as it was, with the
check's reason, when the check fails. Changing a connection's credentials or
settings SHALL return an active connection to draft until it is checked
again.

#### Scenario: a failing check keeps it a draft {#platform/FR-290/S1}
- **GIVEN** a draft connection whose stub provider's check answers "login refused"
- **WHEN** an owner activates it
- **THEN** it stays a draft, the answer names "login refused", and a delivery through it is refused

#### Scenario: new credentials need a new check {#platform/FR-290/S2}
- **GIVEN** an active connection
- **WHEN** an owner changes its credentials
- **THEN** it is a draft until activated again with a passing check

### Requirement: `platform/FR-291` - an organization has at most one default connection per direction

An organization SHALL have at most one default active connection per
direction. Making a connection the default SHALL make the previous default
of that direction no longer the default, in the same transaction. A
delivery that names no connection SHALL go through the default of its
direction, and SHALL be refused with "no connection" when there is none.

#### Scenario: a new default replaces the old {#platform/FR-291/S1}
- **GIVEN** active SMS connections A (default) and B in organization O
- **WHEN** an owner makes B the default
- **THEN** B is the only default for `:sms` in O, and the next SMS delivery goes through B

#### Scenario: no default, no delivery {#platform/FR-291/S2}
- **WHEN** a delivery for `:sms` is asked in an organization with no active SMS connection
- **THEN** it is refused as "no connection", and nothing is sent

### Requirement: `platform/FR-292` - a connection belongs to one organization and never shows its credentials

A connection SHALL be read, changed and used only within its organization,
by the members the product's authority allows. Its credentials SHALL be
stored as declared secrets (`platform/FR-279`) and SHALL be readable by no
member, including the one who entered them; its other settings SHALL be
readable. A provider SHALL receive the credentials only through its call
context, and every call it makes through that context SHALL be logged
with them masked (`platform/FR-285`).

#### Scenario: another organization cannot use it {#platform/FR-292/S1}
- **WHEN** a delivery in organization P names connection C of organization O
- **THEN** it is refused as if C did not exist

#### Scenario: the creator reads settings, not credentials {#platform/FR-292/S2}
- **GIVEN** an owner who created a connection with login "acme" and password "s3cret-pw"
- **WHEN** they read the connection
- **THEN** they see "acme" and no "s3cret-pw"

#### Scenario: the provider's call is logged masked {#platform/FR-292/S3}
- **WHEN** a stub provider delivers through its context, sending the password in a form body
- **THEN** one exchange entry exists for the connection and holds no "s3cret-pw"

### Requirement: `platform/FR-293` - a connection that keeps failing pauses and tells the organization

A connection SHALL count deliveries that fail in a row, and a successful
delivery SHALL reset the count. A failure the provider marks as needing a
person (refused credentials) SHALL pause the connection at once; otherwise
the connection SHALL pause when the count reaches the configured limit. A
pause SHALL record its reason, SHALL stop deliveries through the
connection, and SHALL notify the organization's members of the platform
subject `integration_failing` once per pause.

#### Scenario: the limit pauses and notifies once {#platform/FR-293/S1}
- **GIVEN** a limit of 3 and an active connection whose stub fails each delivery as retryable
- **WHEN** four deliveries are asked
- **THEN** the third pauses the connection, the fourth is refused as paused, and subscribed members are notified once

#### Scenario: refused credentials pause at once {#platform/FR-293/S2}
- **WHEN** the stub fails a delivery marked as needing a person
- **THEN** the connection pauses after that one failure, with the provider's reason

#### Scenario: a success resets the count {#platform/FR-293/S3}
- **GIVEN** two failures in a row, limit 3
- **WHEN** the next delivery succeeds and two more fail
- **THEN** the connection stays active

### Requirement: `platform/FR-294` - an SMS's length is counted in the parts the network bills

The platform SHALL count the parts an SMS text takes: up to 160 characters
in one part and 153 per part beyond, when every character is in the GSM
03.38 alphabet, its extension characters counting two; otherwise up to 70
in one part and 67 per part beyond, counting UTF-16 code units.

#### Scenario: GSM and UCS-2 boundaries {#platform/FR-294/S1}
- **WHEN** the parts are counted for 160 and 161 GSM characters, 80 GSM characters with one `€`, and 70 and 71 Cyrillic characters
- **THEN** the counts are 1, 2, 1, 1 and 2

### Requirement: `platform/FR-295` - a product adds a provider by declaration and one adapter

A product SHALL offer a provider to its organizations by declaring it, with
its direction, in its product declaration and by writing one adapter that
implements the check and the delivery over the platform's call context. The
product SHALL write no connection storage, state handling, default choice,
credential encryption, call logging, pausing or notification code. A
declared adapter that does not implement the provider behaviour SHALL fail
the compile naming the provider.

#### Scenario: a fixture product delivers through a declared provider {#platform/FR-295/S1}
- **GIVEN** a fixture product that declares provider `:pager_gw` for a product direction `:pager` with an adapter implementing only check and deliver
- **WHEN** an owner creates, activates and makes default a connection, and the product asks to deliver a `:pager` message
- **THEN** the adapter's deliver receives the revealed credentials and the settings, one masked exchange entry is written, and the delivery's receipt is returned

#### Scenario: a module that is not a provider fails the compile {#platform/FR-295/S2}
- **WHEN** a fixture product declares a provider whose adapter lacks `deliver/2`
- **THEN** compiling the product fails, naming the provider and the missing callback

### Requirement: `platform/FR-279` - a declared secret is stored encrypted, and a tampered value is refused

A value of an attribute a resource declares secret SHALL be stored encrypted
with an authenticated cipher under the platform key, with a fresh nonce per
write, so the database, a backup or a log of its rows SHALL NOT hold the
plaintext. A stored value that fails authentication, or was written under a
key the platform does not hold, SHALL be refused with an error naming the
resource and attribute and SHALL NOT be returned as garbage or as empty.

#### Scenario: the row holds no plaintext {#platform/FR-279/S1}
- **GIVEN** a fixture resource with secret attribute `api_key`
- **WHEN** a record is created with `api_key` "k-123" and its row is read with plain SQL
- **THEN** the column holds no "k-123", and two records with the same value hold different column values

#### Scenario: a flipped byte is refused {#platform/FR-279/S2}
- **GIVEN** the record of S1, with one byte of its stored `api_key` changed by SQL
- **WHEN** platform code reveals `api_key`
- **THEN** it gets an error naming the resource and `api_key`, and no value

### Requirement: `platform/FR-280` - a production release without the platform key does not start

A release running in production SHALL refuse to start when the platform
secret key is missing or is not 32 bytes, and its message SHALL name the
environment variable and how to make a key. Development and test SHALL
start with a fixed suite key, never a host's.

#### Scenario: no key, no start {#platform/FR-280/S1}
- **WHEN** a production boot check runs with the key variable unset
- **THEN** it fails with a message naming `LAGRANGE_SECRET_KEY` and `openssl rand -base64 32`

#### Scenario: a short key, no start {#platform/FR-280/S2}
- **WHEN** a production boot check runs with a key of 16 bytes
- **THEN** it fails, naming the variable and the required length

### Requirement: `platform/FR-281` - no action returns a secret, and platform code reveals it on record

No read, create, update or generic action SHALL return a declared secret's
value to any actor, and an attempt to load or select it SHALL be refused or
return it redacted. Platform code SHALL get the value only through one
reveal function, which SHALL emit a telemetry event naming the resource,
attribute, record id and caller module, and SHALL NOT include the value in
that event, a log line or an error.

#### Scenario: a read by the owner returns no value {#platform/FR-281/S1}
- **GIVEN** the record of `platform/FR-279/S1` in organization O
- **WHEN** an owner of O reads it through the resource's read action, selecting `api_key`
- **THEN** the result holds no "k-123"

#### Scenario: reveal is observable without the value {#platform/FR-281/S2}
- **WHEN** platform code reveals `api_key` of that record
- **THEN** it gets "k-123", one telemetry event names the resource, `api_key`, the record id and the caller, and no event, log line or metadata holds "k-123"

### Requirement: `platform/FR-282` - an operator rotates the platform key without losing a secret

An operator SHALL be able to rewrite every declared secret in every resource
of the product from the previous key to the current one with one command,
which finds the attributes by introspection. A value readable under neither
key SHALL be left unchanged and reported by resource and id. Running it again
SHALL change nothing.

#### Scenario: rotation rewrites and is idempotent {#platform/FR-282/S1}
- **GIVEN** two fixture resources with secrets written under key K1, and K2 configured as current with K1 as previous
- **WHEN** the operator runs the rotation twice
- **THEN** every value reveals under K2 alone, and the second run reports zero rewritten

#### Scenario: an unreadable value is reported, not destroyed {#platform/FR-282/S2}
- **GIVEN** one row written under a third key K3
- **WHEN** the rotation runs
- **THEN** that row is byte-identical afterwards and the report names its resource and id

### Requirement: `platform/FR-283` - a resource keeps a secret by declaration

A product SHALL make an attribute secret by naming it in its resource's
secret declaration, and SHALL write no cipher, key handling, policy or
redaction code for it. A declared secret that names no attribute of the
resource, or an attribute whose type cannot be encrypted, SHALL fail the
compile naming the resource and the attribute.

#### Scenario: a declaration alone encrypts {#platform/FR-283/S1}
- **GIVEN** a fixture resource whose only secret code is the declaration of `token` as a secret
- **WHEN** a record is created, read by an actor and revealed by platform code
- **THEN** the row holds no plaintext, the read holds no value, and the reveal returns it

#### Scenario: an unknown attribute fails the compile {#platform/FR-283/S2}
- **WHEN** a fixture resource declares secret `pasword` and has no such attribute
- **THEN** compiling it fails with a message naming the resource and `pasword`

### Requirement: `platform/FR-337` - a test run reads no setting from a .env file

In the `:test` config environment the framework's development env file SHALL
set no environment variable from a `.env` file, the project's or the main
checkout's. A variable set in the shell that runs the suite SHALL be kept.
The kernel SHALL expose the file reading as one function, which the
development env file calls outside `:test` and `:prod`, and which a task
that runs real service calls may call before its suite starts so that it
sees the developer's `.env`.

#### Scenario: a test run does not see the developer's .env {#platform/FR-337/S1}
- **GIVEN** a project whose `.env` sets `LAGRANGE_SANDBOX_MECHANISMS=beam` and a shell that does not set it
- **WHEN** its config is read in `:test`
- **THEN** `LAGRANGE_SANDBOX_MECHANISMS` is unset

#### Scenario: a live run loads the file itself {#platform/FR-337/S2}
- **GIVEN** the same project
- **WHEN** a task calls the kernel's loader before its suite starts
- **THEN** `LAGRANGE_SANDBOX_MECHANISMS` is `beam`, and a variable the shell already set keeps its value

### Requirement: `platform/FR-276` — the web kit ships the UI method

`lagrange_web_kit` SHALL ship a `ui-method` skill at `usage-rules/skills/ui-method/SKILL.md`, in its package files, which a product syncs with `package_skills: [:lagrange_web_kit]`. The skill SHALL give the order of work, rank to treatment, space by context, the colour and accent budget, shape and depth, action priority, states, interaction and access, the look checklist and the kit-first ladder in roles, and SHALL send the reader to `mix gatehouse.kit` and `mix usage_rules.docs` for the product's own names.

#### Scenario: the skill ships {#platform/FR-276/S1}
- **GIVEN** the package
- **WHEN** its files are read
- **THEN** the skill's frontmatter names `ui-method` and the package files include `usage-rules`

#### Scenario: roles, not a product's tokens {#platform/FR-276/S2}
- **GIVEN** the skill
- **WHEN** it is read
- **THEN** it names `mix gatehouse.kit` and `mix usage_rules.docs`, and no product or product token

### Requirement: `platform/FR-341` - a package's unauthorized calls only fall

The gates SHALL count, per package, the calls in `lib` that turn
authorization off, by parsed source, and SHALL fail a package whose count
is above its row in `ops/baselines/unauthorized_calls.ceiling`. A package
with no row is held at zero. A row SHALL only fall.

#### Scenario: a new unauthorized call fails {#platform/FR-341/S1}
- **WHEN** a package at its row gains `authorize?: false`
- **THEN** the check names the package, its row and the new line

#### Scenario: text that says the words does not count {#platform/FR-341/S2}
- **WHEN** a moduledoc or a comment says `authorize?: false`
- **THEN** the count does not change

### Requirement: `platform/FR-127` — a declared invariant is checked in the transaction that could break it

After an action an `invariant` lists in `after` succeeds, and before its
transaction commits, the rows of `on` that the action touched SHALL be
read once, filtered to those where `holds` is false. A row the action did
not touch SHALL NOT be read on that path. With no `keys`, the touched row
SHALL be the action's own record. A declaration whose `holds` names a field
`on` does not have, or whose `after` names an action the resource does not
have, SHALL fail compilation naming the invariant and the field or action.

#### Scenario: a refusing invariant rolls the action back {#platform/FR-127/S1}
- **GIVEN** an invariant `never_overdrawn` on a grant resource with `holds expr(credits_left >= 0)`, `after [:draw]` and `enforce :refuse`
- **WHEN** a draw would leave a grant at -5
- **THEN** the action returns an error carrying the invariant's explained text, and no row the action wrote remains

#### Scenario: an untouched broken row does not refuse {#platform/FR-127/S2}
- **GIVEN** a grant already at -5 written before the invariant was declared
- **WHEN** a draw touches only another grant and leaves it at 10
- **THEN** the draw succeeds

#### Scenario: an unknown field does not compile {#platform/FR-127/S3}
- **WHEN** a resource declares an invariant whose `holds` names `credit_left` and `on` has no such field
- **THEN** compilation fails naming the invariant and `credit_left`

### Requirement: `platform/FR-128` — enforcement follows the tenant's setting, and a report reaches the product

`enforce` SHALL resolve, for each check, to `:refuse`, `:report` or `:off`;
a `{Module, :fun}` reference SHALL be called with the tenant and the
invariant. Under `:report` the action SHALL commit unchanged, and after the
commit one issue per broken row SHALL be handed to the product's issue sink
module, naming the invariant, the row's key, the values `holds` read, the
action and the actor. Under `:off` nothing SHALL be read. A rolled-back
action SHALL hand nothing to the sink. A product with a reporting
invariant and no sink module SHALL fail its boot check naming the
invariant.

#### Scenario: a tenant that accepts the shortfall gets an issue {#platform/FR-128/S1}
- **GIVEN** an invariant whose `enforce` callback answers `:report` for tenant A and `:refuse` for tenant B
- **WHEN** the same breaking draw runs in each tenant
- **THEN** tenant A's draw commits and the sink receives one issue naming the row; tenant B's draw is refused and the sink receives nothing

#### Scenario: a reporting invariant without a sink stops the boot {#platform/FR-128/S2}
- **WHEN** a product declares a reporting invariant and configures no sink
- **THEN** the boot stops naming the invariant

### Requirement: `platform/FR-219` — a reconciliation finds what the transaction missed

A reconciliation sweep SHALL read, per tenant, every row of `on` for each
declared invariant that is not `:off` for that tenant, and every position
its `scan` module reports, and hand each broken row to the issue sink. Two
runs over unchanged data SHALL hand the sink the same issues, each keyed by
invariant and row, so the sink can keep one open issue per key. The sweep
SHALL run on the platform sweeps queue.

#### Scenario: a row broken outside the action path is found {#platform/FR-219/S1}
- **GIVEN** a grant set to -5 by a direct write that bypassed the action
- **WHEN** the reconciliation runs for that tenant
- **THEN** the sink receives one issue naming the grant, and a second run hands the same key again

### Requirement: `platform/FR-338` - a lost node's job runs again in minutes, and a running job is left alone

The platform's job queue SHALL set a job back to available once ten minutes
have passed since its node last renewed it. A node SHALL renew the executing
jobs its own queues run each minute, and SHALL renew none after it has
renewed that job for two hours. A job its node still renews SHALL NOT be
rescued and SHALL NOT be discarded.

#### Scenario: a job the node runs is not rescued {#platform/FR-338/S1}
- **WHEN** a queue has run a job for fifteen minutes and the keeper has renewed it
- **THEN** the rescuer leaves it executing and its attempt is not spent

#### Scenario: a hung job is bounded {#platform/FR-338/S2}
- **WHEN** a job has been renewed for two hours
- **THEN** the keeper renews it no more and the rescuer takes it

#### Scenario: a lost node's job runs again {#platform/FR-338/S3}
- **WHEN** a job has been executing for eleven minutes with no renewal
- **THEN** the rescuer makes it available

### Requirement: `platform/FR-340` - a topic that carries a tenant's data names the tenant

`mix pubsub.check` SHALL report, beside `platform/FR-120`, each publication of
an isolated resource whose topic names no tenant, and each function that
builds a topic with no tenant in its arguments, outside a shrinking allowance
that gives a reason for each.

#### Scenario: a publication with no tenant is reported {#platform/FR-340/S1}
- **WHEN** an isolated resource publishes `["documents", :id]`
- **THEN** the check reports the module, the line and the publication

#### Scenario: a publication that names the tenant passes {#platform/FR-340/S2}
- **WHEN** it publishes `[:tenant_id, :id]`
- **THEN** nothing is reported

#### Scenario: a topic function with no tenant is reported {#platform/FR-340/S3}
- **WHEN** a module defines `topic(project_id)` and no row allows it
- **THEN** the check reports it, and a row with a reason silences it

### Requirement: `platform/FR-277` - a product's framework pin is on the framework's main

`mix lagrange.upgrade <ref>` SHALL warn, naming the ref and the
framework's `main`, when `<ref>` is not reachable from the framework's
`origin/main`, and SHALL go on with the bump. A product that adds the
`framework_pin` step SHALL fail its `prepush` when the Lagrange ref its
`mix.lock` pins is not reachable from that `origin/main`, naming the ref
and the branches of the framework that hold it. The step SHALL pass for a
product whose pin is a path dependency.

#### Scenario: a bump to an unmerged branch warns {#platform/FR-277/S1}
- **GIVEN** a framework repository whose `origin/main` does not hold commit C, and a branch `fix/x` that does
- **WHEN** `mix lagrange.upgrade C --dry-run` runs
- **THEN** it prints a warning naming C and `main`, and exits 0

#### Scenario: prepush refuses an unmerged pin {#platform/FR-277/S2}
- **GIVEN** a product whose `mix.lock` pins C from S1
- **WHEN** the `framework_pin` step runs
- **THEN** it fails naming C and `fix/x`

#### Scenario: a pin on main, and a path pin {#platform/FR-277/S3}
- **GIVEN** a product pinned to a commit of `origin/main`, and another pinned by `path:`
- **WHEN** the `framework_pin` step runs for each
- **THEN** both pass

### Requirement: `platform/FR-344` - `mail` and `sms` are catalog items, and a text with no provider is recorded and not sent

`lagrange_hosting` SHALL declare `mail` and `sms` items of `kind:
integration`. An environment of a project with the `sms` item SHALL
receive `SMS_URL` and `SMS_TOKEN`. A text posted there SHALL be
validated as the kernel's `:sms` direction validates it. With no active
`:sms` connection for the project's organization, the text SHALL be
recorded with outcome `not_sent` and the reason that no SMS provider is
connected, and no request SHALL leave the platform. With one, the text
SHALL be delivered through it.

#### Scenario: the catalog lists both items {#platform/FR-344/S1}
- **WHEN** a product reads the item declarations of its installed packages
- **THEN** `mail` and `sms` are listed with `kind: integration`

#### Scenario: a text with no provider is recorded only {#platform/FR-344/S2}
- **GIVEN** a project with the `sms` item and no `:sms` connection
- **WHEN** the application posts `{to: "+15550100", text: "Your order is ready"}` with its token
- **THEN** the answer is 202 and one outcome row reads `not_sent` with the reason
- **AND** no outside request is made

#### Scenario: an invalid text is refused with the direction's reason {#platform/FR-344/S3}
- **WHEN** the application posts a text with an empty phone
- **THEN** the answer is 422 naming "an SMS names no phone", and no row is written

### Requirement: `platform/FR-362` - payments and sign-in providers are connections of their organization

The kernel SHALL declare the directions `:payments` and `:sign_in`, used
by call. A product SHALL declare the providers it offers for each, and an
organization SHALL connect them under `platform/FR-289` to
`platform/FR-293`: a check before activation, one default per direction,
credentials no member reads. `Lagrange.Integrations.use/3` SHALL hand a
provider the context of the organization's connection, and every call it
makes SHALL be logged masked.

#### Scenario: a payment starts with the organization's own keys {#platform/FR-362/S1}
- **GIVEN** organization O with an active `:payments` connection to the fake provider holding key "sk-o"
- **WHEN** a payment is started through `use(O, :payments, fun)`
- **THEN** the provider receives "sk-o", the exchange log holds the call with "sk-o" masked, and organization P's connection is never read

#### Scenario: an unchecked payments connection is not used {#platform/FR-362/S2}
- **WHEN** an owner creates a `:payments` connection whose check answers "invalid key" and a payment is asked through it
- **THEN** the connection stays a draft and the payment is refused as "no connection"

### Requirement: `platform/FR-363` - a product learns what a need lacks and which providers would meet it

`Lagrange.Integrations.missing/2` SHALL answer, for each need (a
direction, features and an optional currency) that no active connection
of the organization meets, the declared providers whose stated features
and currencies meet it, and nothing for a need already met. A stub
provider SHALL NOT be offered in production (`platform/FR-289`).

#### Scenario: rubles need a ruble provider {#platform/FR-363/S1}
- **GIVEN** a product declaring Stripe and Tochka for `:payments`, and an organization with no payments connection
- **WHEN** `missing/2` is asked for `%{direction: :payments, features: [:one_time], currency: "RUB"}`
- **THEN** it answers that need with the providers whose currencies include RUB

#### Scenario: a met need answers nothing {#platform/FR-363/S2}
- **WHEN** the organization activates a connection meeting the need and asks again
- **THEN** `missing/2` answers an empty list

#### Scenario: a recurring need skips one-time providers {#platform/FR-363/S3}
- **WHEN** a need asks for `[:recurring]` and the organization's only connection is to a provider without it
- **THEN** the need is answered with the declared providers that state `:recurring`

### Requirement: `platform/FR-364` - a provider's callback is read through its connection and never trusted

An inbound callback SHALL be routed by the connection id in its path. The
provider SHALL verify it with that connection's credentials, and the
payment SHALL be fetched again through the same connection before any
state changes. A callback for an unknown, archived or other
organization's connection SHALL change nothing and SHALL be answered with
the provider's refused status.

#### Scenario: a forged paid callback changes nothing {#platform/FR-364/S1}
- **WHEN** a callback claims payment "p1" paid and the fetch through the connection answers it pending
- **THEN** nothing is marked paid and the fetch is logged

#### Scenario: a callback names another organization's connection {#platform/FR-364/S2}
- **WHEN** a callback on organization O's host names organization P's connection
- **THEN** it is refused as unknown and nothing of P is read

### Requirement: `platform/FR-239` - a submitted form returns the person to the address they sent it from

After a person submits a form on a generated page, saved or refused,
they SHALL land on the address they submitted it from, path and query,
in both renders. A plain form SHALL return only to an address the
application serves; any other address SHALL fall back to the page the
form belongs to.

#### Scenario: a searched list stays searched {#platform/FR-239/S1}
- **GIVEN** a plain page with a searched and paged list at `/?q=milk&page=2`
- **WHEN** the person adds a row there, and then submits the same form with a required input blank
- **THEN** both responses redirect to `/?q=milk&page=2`, and the refused one shows the refusal there

#### Scenario: a live page keeps its address {#platform/FR-239/S2}
- **GIVEN** a live page at `/?q=milk`
- **WHEN** the person adds a row there
- **THEN** the page's address is still `/?q=milk`

#### Scenario: an address on another host is not followed {#platform/FR-239/S3}
- **GIVEN** a plain page's form
- **WHEN** it is posted with `_return` set to `//elsewhere.example/` or to a path the application does not serve
- **THEN** the redirect goes to the form's own page

### Requirement: `platform/FR-306` - an organization connects its own mail server, checked before use

An owner SHALL connect an organization's own mail server by its address,
port, TLS mode, user name, password and sender. Activating the connection
SHALL log in to the server without sending mail, and SHALL leave the
connection a draft with the server's answer when the login fails. A server
whose address resolves to a private, loopback or link-local address SHALL
be refused before any connection is made.

#### Scenario: a wrong password stays a draft {#platform/FR-306/S1}
- **GIVEN** a test SMTP server with TLS that refuses the login with `535 5.7.8 Authentication failed`
- **WHEN** an owner activates a connection to it with a wrong password
- **THEN** the connection stays a draft, shows the server's answer, and the server received no message

#### Scenario: a private address is refused {#platform/FR-306/S2}
- **WHEN** an owner activates a connection whose server name resolves to `10.0.0.5`
- **THEN** the connection stays a draft with "address not allowed", and no connection to that address was made

### Requirement: `platform/FR-307` - an organization's mail leaves through its own server, over verified TLS, from its own address

A mail sent through an organization's connection SHALL go to its server
over TLS that verifies the server's certificate and name, SHALL carry the
connection's sender address and name, and SHALL carry a message id built
from the message's stable reference, so a resend after a lost reply is the
same mail to a mail program.

#### Scenario: delivered from the organization's address {#platform/FR-307/S1}
- **GIVEN** an active connection to a test SMTP server with a certificate from the test authority and sender `Studio <office@studio.test>`
- **WHEN** a mail is delivered through it
- **THEN** the server received it over TLS with `From: Studio <office@studio.test>`, and its `Message-ID` is built from the message's reference

#### Scenario: a certificate for another name is refused {#platform/FR-307/S2}
- **GIVEN** a test server whose certificate names `other.test`
- **WHEN** a mail is delivered through a connection to `smtp.studio.test`
- **THEN** no mail is sent, and the delivery fails as transient with a certificate error

### Requirement: `platform/FR-308` - the server's answer decides what happens to the mail

The provider SHALL answer a mail the server accepted with its reply as the
receipt; a refusal for a wrong or missing login as one that needs a person;
any other permanent refusal as permanent for that mail; a temporary
refusal, a dropped connection or a timeout as transient.

#### Scenario: four answers {#platform/FR-308/S1}
- **WHEN** the test server answers `250 2.0.0 queued as 7F3`, `535 5.7.8`, `550 5.1.1 no such user` and `451 4.3.0 try later` to four mails
- **THEN** the provider answers accepted with receipt `queued as 7F3`, a failure needing a person, a permanent failure, and a transient failure, in that order

### Requirement: `platform/FR-309` - notifications use the organization's mail when it has one, and sign-in mail never does

A notification by email for a person of an organization SHALL be sent
through the organization's default active mail connection when one exists,
and through the platform's mailer otherwise or when that delivery fails.
Mail about signing in or the account itself SHALL always be sent through
the platform's mailer.

#### Scenario: no connection, platform mailer {#platform/FR-309/S1}
- **GIVEN** an organization with no mail connection and a product declaring the kernel mail channel adapter
- **WHEN** a notification by email is sent to one of its members
- **THEN** the platform mailer sent it from the platform's address

#### Scenario: a paused connection falls back once {#platform/FR-309/S2}
- **GIVEN** an organization whose default mail connection is paused
- **WHEN** a notification by email is sent to one of its members
- **THEN** the platform mailer sent it once, and the organization's server received nothing

#### Scenario: sign-in mail stays on the platform {#platform/FR-309/S3}
- **GIVEN** an organization with an active default mail connection
- **WHEN** one of its members asks for a sign-in link
- **THEN** the platform mailer sent the link, and the organization's server received nothing

### Requirement: `platform/FR-310` - each mail exchange is logged without its secrets

Every exchange with an organization's mail server SHALL be recorded in the
exchange log with the server, port, TLS mode, sender, number of
recipients, size and the server's reply, and SHALL NOT contain the
password, in clear or in any encoding the login used.

#### Scenario: a logged login carries no password {#platform/FR-310/S1}
- **GIVEN** a connection whose password is `Pa55-word!`
- **WHEN** a mail is delivered and the exchange log entry is read
- **THEN** the entry names the server, port 465, `ssl`, the sender, 1 recipient, the size and `250 2.0.0 queued as 7F3`, and neither the password nor its base64 form, alone or as `\0user\0password`, appears in the entry or the application log

### Requirement: `platform/FR-109` — a git-pinned dependency's ref sits on its release line

Each git-pinned dependency's ref SHALL be reachable from a branch that the dependency's pin row names. A row naming a branch other than the dependency's release branch SHALL carry an owner and an end date. The gate SHALL fail a ref that no named branch holds, naming the dependency, the ref and the branches that do hold it.

#### Scenario: a ref on a side branch only {#platform/FR-109/S1}
- **GIVEN** a pin row naming `main` for a dependency whose ref only `sandbox-gateway` holds
- **WHEN** the gate runs
- **THEN** it fails naming the dependency, the ref and `sandbox-gateway`

#### Scenario: recorded debt {#platform/FR-109/S2}
- **GIVEN** a row naming `sandbox-gateway` with an owner and an end date still ahead
- **WHEN** the gate runs on that ref
- **THEN** it passes and reports the row as debt

#### Scenario: a ref on the release branch {#platform/FR-109/S3}
- **GIVEN** a row naming `main` and a ref that `main` holds
- **WHEN** the gate runs
- **THEN** it passes

### Requirement: `platform/FR-129` — a git-pinned dependency's ref sits in a release tag

Each git-pinned dependency's ref SHALL be an ancestor of, or equal to, a release tag of that dependency. A pin row MAY waive this with an owner and an end date. The gate SHALL fail a ref that no release tag holds and no live waiver covers, naming the dependency, the ref and the newest release tag on the row's branch.

#### Scenario: an untagged ref {#platform/FR-129/S1}
- **GIVEN** a pin row with no tag waiver and a ref that no release tag holds
- **WHEN** the gate runs
- **THEN** it fails naming the dependency, the ref and the newest release tag on the row's branch

#### Scenario: a tag cut without the pinned commit {#platform/FR-129/S2}
- **GIVEN** a release tag on `main` whose history lacks the pinned ref
- **WHEN** the gate runs
- **THEN** that tag does not satisfy the check, and the gate fails

#### Scenario: a tagged ref {#platform/FR-129/S3}
- **GIVEN** a ref that a release tag holds
- **WHEN** the gate runs
- **THEN** it passes

#### Scenario: a waived tag {#platform/FR-129/S4}
- **GIVEN** a row waiving the tag with an owner and an end date still ahead
- **WHEN** the gate runs on an untagged ref
- **THEN** it passes and reports the row as debt

### Requirement: `platform/FR-373` - the upgrade reads a product's sources only when a step applies, without a per-file timeout

`Lagrange.Product.Upgrade.run/5` SHALL read a product's sources only when an
upgrade step lies between the two refs, read them with bounded concurrency and
no per-file timeout, and on failure name every file that does not parse at once.

#### Scenario: no step applies {#platform/FR-373/S1}
- **GIVEN** a product with sources that do not parse and no step between the refs
- **WHEN** the upgrade runs
- **THEN** it reads no source and fails on nothing

#### Scenario: every unparseable file at once {#platform/FR-373/S2}
- **GIVEN** a product whose `lib/bad.ex` and `test/bad_test.exs` do not parse
- **WHEN** an upgrade step applies
- **THEN** the upgrade fails naming both files and not the good one

### Requirement: `platform/FR-332` — the components pages call and the generator's dependency list are stated

`LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` SHALL be tagged `tier: :public`, and `LagrangeGen` SHALL be tagged `tier: :extension`. Each SHALL have its public functions in its package's `api.snapshot`.

#### Scenario: the web kit's page components are public {#platform/FR-332/S1}
- **WHEN** the web kit's moduledoc metadata and `api.snapshot` are read
- **THEN** `LagrangeWeb.Layouts` and `LagrangeWeb.Live.PasskeyOffer` carry `tier: :public`, and the snapshot lists `LagrangeWeb.Layouts.flash_group/1` and `LagrangeWeb.Live.PasskeyOffer.notice/1`

#### Scenario: the generator's dependency list is an extension point {#platform/FR-332/S2}
- **WHEN** the generator's moduledoc metadata and `api.snapshot` are read
- **THEN** `LagrangeGen` carries `tier: :extension`, and the snapshot lists `LagrangeGen.dependencies/0`

### Requirement: `platform/FR-224` — setup runs the registered extensions' steps

A release's setup SHALL run the kernel's steps, then each registered extension's declared setup steps in registration order, with the product's own extension last, and SHALL report each step by name as `ok`, `skipped` or `FAILED`. A step name that two extensions declare SHALL stop setup before any step runs. The host's setup units SHALL run the framework's setup unless the product names its own module.

#### Scenario: framework seeds run without a product module {#platform/FR-224/S1}
- **GIVEN** a product with model access and billing registered and no `Release` module
- **WHEN** the setup unit runs
- **THEN** it prints `setup: migrate ok`, `setup: seed_plan_caps ok` and `setup: seed_billing_plans ok`, in that order

#### Scenario: a duplicate step name {#platform/FR-224/S2}
- **GIVEN** two registered extensions that both declare a step named `seed`
- **WHEN** setup runs
- **THEN** it halts with status 1 naming both extensions, and no step has run

### Requirement: `platform/FR-225` — an extension declares its operator commands

An extension MAY declare operator commands, each a name, a function and a one-line summary. `mix lagrange.op NAME` in development and the release's operator entry point SHALL run the declared function, print its result, and exit non-zero on error. An unknown name SHALL list the declared ones.

#### Scenario: a declared command runs in a release {#platform/FR-225/S1}
- **GIVEN** the accounts extension declares `telegram.register`
- **WHEN** the operator evaluates `Lagrange.Platform.Release.op("telegram.register", [])` in the release
- **THEN** the webhook is registered and the result is printed

#### Scenario: an unknown command {#platform/FR-225/S2}
- **WHEN** the developer runs `mix lagrange.op nope`
- **THEN** it exits non-zero listing the declared commands with their summaries

### Requirement: `platform/FR-226` — the mailer checks its configuration at boot

A production boot SHALL stop, naming what is missing, when no mailer adapter is configured or the configured adapter lacks its key. A boot in another environment SHALL log the same message and continue.

#### Scenario: production without a mail key {#platform/FR-226/S1}
- **GIVEN** a production release configured for the UnisenderGo adapter with no `UNISENDER_GO_API_KEY`
- **WHEN** it boots
- **THEN** the boot stops naming `UNISENDER_GO_API_KEY`

### Requirement: `platform/FR-227` — development reads the project's `.env`

A product that imports the framework's development env file SHALL have the variables of its project's `.env` set at config time, outside production, with a variable already set in the environment winning. In a git worktree without its own `.env`, the main checkout's `.env` SHALL be read.

#### Scenario: a worktree reads the main checkout's file {#platform/FR-227/S1}
- **GIVEN** a worktree with no `.env` and a main checkout whose `.env` sets `LAGRANGE_AI_ANTHROPIC_KEY`
- **WHEN** the developer runs `mix run -e 'IO.puts System.get_env("LAGRANGE_AI_ANTHROPIC_KEY") != nil'` in the worktree
- **THEN** it prints `true`

### Requirement: `platform/FR-228` — every variable a package reads has an owning row

Every `LAGRANGE_*` environment variable that the kernel or a package contributing `lagrange_extensions` reads through `System.get_env/fetch_env` or `Lagrange.Env.get/fetch`, in `lib` outside `lib/mix/` and outside a `quote`, SHALL be declared by an extension's `config_keys` row, except the suite and tooling switches the guard names: `LAGRANGE_PATH`, `LAGRANGE_DB_HOST`, `LAGRANGE_DB_PORT`, `LAGRANGE_INTEGRATION_CLI` and `LAGRANGE_TEST_DB_*`. The framework SHALL declare the endpoint's bind address, the sandbox database password and maintenance database, and the sandbox credential key. A product SHALL read none of them by hand.

#### Scenario: the bind address from the framework {#platform/FR-228/S1}
- **GIVEN** a product with no runtime config for its endpoint's address and `LAGRANGE_HTTP_BIND=127.0.0.1`
- **WHEN** it boots
- **THEN** the endpoint listens on `127.0.0.1` only

#### Scenario: an undeclared read fails the suite {#platform/FR-228/S2}
- **GIVEN** a package `lib` file that reads `LAGRANGE_NEW_THING` and no extension that declares it
- **WHEN** the kernel's suite runs
- **THEN** a test fails naming the variable, the file and the line

### Requirement: `platform/FR-229` — the framework exports a rehearsal copy

The framework SHALL export a product's database for a restore rehearsal with no product module, applying each registered extension's declared rewrites in order. The host's rehearsal unit SHALL call the framework's export unless the product names its own module.

#### Scenario: hosting's credentials are re-encrypted in the export {#platform/FR-229/S1}
- **GIVEN** a product with hosting registered and an application credential encrypted under the production key
- **WHEN** the rehearsal export runs with a rehearsal key
- **THEN** the exported credential decrypts under the rehearsal key and not under the production key

### Requirement: `platform/FR-230` — a renamed worker's queued jobs follow the rename

An extension MAY declare former worker names, each mapped to one of its own current modules. Setup and boot SHALL rewrite each job that is not yet complete and names a former worker to name its current module, so that no queued job fails for a renamed module.

#### Scenario: a queued job of a renamed worker runs {#platform/FR-230/S1}
- **GIVEN** an available job whose worker is a declared former name
- **WHEN** the release boots and the queue runs
- **THEN** the job runs as the current module and completes

### Requirement: `platform/FR-231` — hosting is the default hosting port

When lagrange_hosting is registered and the product configures no hosting port, the platform's hosting port SHALL resolve to hosting's own adapter. A port the product configures SHALL win.

#### Scenario: no product adapter {#platform/FR-231/S1}
- **GIVEN** hosting registered and no `Lagrange.Platform.Ports.Hosting` configured
- **WHEN** the platform asks the hosting port for an application's status
- **THEN** hosting's adapter answers

### Requirement: `platform/FR-141` - an upgrade that retargets a call names each call site and its new answers

An upgrade step that rewrites calls of one function into calls of
another SHALL print one notice per rewritten call. The notice SHALL name
the file and line and the answers the new function gives that the old
one did not, as the step states them. A step that rewrote no call SHALL
print nothing.

#### Scenario: two call sites {#platform/FR-141/S1}
- **GIVEN** a product whose two files call `Lagrange.Engine.signal/4`
- **WHEN** the upgrade step `2917ace1` runs
- **THEN** both calls name `Lagrange.Engine.Port.AgentRuns.signal/4`, and the upgrade prints two notices, each naming its file and line and `{:error, %Refused{reason: :run_finished}}`

#### Scenario: nothing to retarget {#platform/FR-141/S2}
- **GIVEN** a product with no call of `Lagrange.Engine.signal/4`
- **WHEN** the upgrade step `2917ace1` runs
- **THEN** no file changes and no notice names the step

### Requirement: `platform/FR-284` - each logged outside call leaves one entry, even when its caller rolls back

An outside call made through the platform's call path with a log context
SHALL leave exactly one exchange entry, with the organization, the
references the context names (connection, message), the operation, a
summary of request and response bounded in size, the duration and the
outcome (success, or the failure's kind). The entry SHALL be kept when the
transaction around the call rolls back. A call without a log context SHALL
leave no entry.

#### Scenario: a refused call is recorded {#platform/FR-284/S1}
- **GIVEN** a stub provider that answers 422 with a JSON error body
- **WHEN** platform code calls it with a log context naming organization O, connection C and message M
- **THEN** one entry exists in O for C and M with outcome `refused`, the status, the error body's text and a duration

#### Scenario: a rollback keeps the entry {#platform/FR-284/S2}
- **WHEN** the call of S1 is made inside a transaction that then rolls back
- **THEN** the entry of S1 still exists

#### Scenario: no context, no entry {#platform/FR-284/S3}
- **WHEN** the same call is made without a log context
- **THEN** no entry is written and the result equals that of S1

### Requirement: `platform/FR-285` - no secret reaches an entry in any form

An entry SHALL NOT hold a secret value the log context names, in its plain,
URL-encoded, Base64 or HTTP Basic form, nor the value of a header or body
key the platform treats as sensitive, in JSON, form or query encoding. A
masked value SHALL be replaced by one marker, and the rest of the summary
SHALL stay readable.

#### Scenario: a secret in every encoding is masked {#platform/FR-285/S1}
- **GIVEN** secret "p@ss w0rd/1" named in the log context
- **WHEN** a call sends it in a query string, a form body, a JSON body, a Basic header and a Base64 field
- **THEN** the entry holds none of the five encodings and holds the marker in each place

#### Scenario: sensitive keys are masked without being named {#platform/FR-285/S2}
- **WHEN** a call sends header `X-Api-Key`, JSON key `password` and query key `token` with values the context does not name
- **THEN** the entry holds the marker for each value and keeps every other header and key

#### Scenario: masking is total over generated input {#platform/FR-285/S3}
- **WHEN** the redactor runs over generated bodies that embed generated secrets in the forms of S1
- **THEN** no output holds any of the secrets in any of those forms

### Requirement: `platform/FR-286` - the failure a caller sees and the platform's log are masked too

When a logged call fails, the error returned to the caller and every log
line the call path writes SHALL be masked as entries are, so a product that
stores or prints the error SHALL NOT leak a secret the log context named.

#### Scenario: an error carrying the credential is masked {#platform/FR-286/S1}
- **GIVEN** a stub that answers 401 and echoes the request's Authorization header in its body
- **WHEN** platform code calls it with a log context naming the credential and inspects the returned error
- **THEN** the inspected error and the captured log hold the marker and not the credential

### Requirement: `platform/FR-287` - members read their organization's entries, and old entries expire

A member of an organization SHALL read its entries for one connection or
one message, newest first and a page at a time. Nobody SHALL read another
organization's entries. Entries SHALL be removed after a retention age the
environment configures, by a declared prune (`platform/FR-026`).

#### Scenario: entries of a message, in order {#platform/FR-287/S1}
- **GIVEN** three entries for message M in organization O
- **WHEN** a member of O reads the entries for M
- **THEN** they get the three, newest first

#### Scenario: another organization reads nothing {#platform/FR-287/S2}
- **WHEN** a member of organization P reads the entries for M of O by M's id
- **THEN** they get none

### Requirement: `platform/FR-288` - a product logs an outside call with one option

A product SHALL get a redacted, rollback-proof exchange entry by passing a
log context to the platform's call path, naming the organization, its
references and its secrets, and SHALL write no logging, masking or
transaction code for it. A product's own masking rule SHALL be addable by
naming extra sensitive keys in the context.

#### Scenario: a fixture provider logs by option {#platform/FR-288/S1}
- **GIVEN** a fixture product adapter whose only logging code is the log context on its call, with extra sensitive key `pin`
- **WHEN** it calls a stub sending `pin` and a named secret
- **THEN** one entry exists, masking both

### Requirement: `platform/FR-318` - an app takes a Lagrange package with one call

A product `mix.exs` SHALL take each Lagrange package as `{:name,
lagrange(:name)}`, optionally followed by options of its own, where the
private function `lagrange/1` SHALL return `path:` the package directory
under `LAGRANGE_PATH`, else under the umbrella root's `deps/lagrange`, and
`env: Mix.env()`. `lagrange_kernel.upgrade` SHALL rewrite each `path:` into
the checkout, with or without `env: Mix.env()`, into that form, keep every
other option of the line, define `lagrange/1` once per file, and remove an
attribute that held the checkout path once nothing reads it. A line it
cannot rewrite SHALL stay as it is and SHALL be reported by file and line.
`Lagrange.Product.Wiring.findings/1` SHALL name a `path:` into the checkout
outside `lagrange/1` and an `env:` written beside a `lagrange/1` call. No
finding SHALL fail a build.

#### Scenario: the upgrade rewrites an attribute form {#platform/FR-318/S1}
- **GIVEN** a fixture app `mix.exs` with `@lagrange System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__)` and `{:lagrange_engine, path: "#{@lagrange}/packages/lagrange_engine", env: Mix.env(), only: :test}`
- **WHEN** `mix lagrange_kernel.upgrade` runs
- **THEN** the line reads `{:lagrange_engine, lagrange(:lagrange_engine) ++ [only: :test]}`, the attribute is gone, `lagrange/1` is defined once, and a second run changes nothing

#### Scenario: the call follows the variable {#platform/FR-318/S2}
- **GIVEN** the rewritten app of S1 and `LAGRANGE_PATH` naming a fixture framework clone
- **WHEN** `mix deps.loadpaths` runs
- **THEN** `lagrange_engine` loads from that clone, and with the variable unset it loads from `deps/lagrange/packages/lagrange_engine`

#### Scenario: a hand form is named {#platform/FR-318/S3}
- **GIVEN** an app `mix.exs` holding one `path:` into the checkout and one `lagrange(:lagrange_kernel) ++ [env: :test]`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names both lines with the form to write, and `mix compile` still exits 0

#### Scenario: an unparsed line is kept {#platform/FR-318/S4}
- **GIVEN** an app `mix.exs` whose Lagrange line builds its path through a local variable
- **WHEN** `mix lagrange_kernel.upgrade` runs
- **THEN** the line is unchanged and the report names its file and line

### Requirement: `platform/FR-319` - one dependency fetch gives a product what its tests compile

A Lagrange package SHALL NOT declare `optional: true` a dependency its own
compile needs in the env a product loads it in, and a package a product
takes `only: :test` SHALL NOT limit its own dependencies with `only:`. A
product whose apps take `lagrange_test_kit_web` `only: :test` SHALL compile
its tests after one `mix deps.get` run in `:dev`. A kernel test over every
`packages/*/mix.exs` SHALL fail on a package `mix.exs` that breaks either rule, naming the package,
the dependency and the line.

#### Scenario: a dev fetch is enough for the tests {#platform/FR-319/S1}
- **GIVEN** a fixture product whose web app takes `lagrange_test_kit_web` through `lagrange/1` with `only: :test`, and an empty `deps`
- **WHEN** `mix deps.get` runs with `MIX_ENV` unset, then `MIX_ENV=test mix compile`
- **THEN** both exit 0 and `deps/phoenix_test` and `deps/phoenix_test_playwright` exist

#### Scenario: a hidden need is refused {#platform/FR-319/S2}
- **GIVEN** a fixture package declaring `{:igniter, "~> 0.6", optional: true}` and a module that calls `Igniter` outside `Code.ensure_loaded?/1`
- **WHEN** the package dependency test runs
- **THEN** it fails naming the package, `igniter` and the line

#### Scenario: gatehouse compiles without a product line {#platform/FR-319/S3}
- **GIVEN** a fixture product taking `gatehouse` through `lagrange/1` with no `igniter` line of its own
- **WHEN** `MIX_ENV=test mix compile` runs after `mix deps.get`
- **THEN** it exits 0

### Requirement: `platform/FR-320` - the test template compiles from the product's lock

`Lagrange.Platform.Release.Template.build/3`, run inside a product, SHALL
resolve every dependency it compiles from the product's `mix.lock`. When
the product's lock and the framework checkout's lock name different
versions of a dependency the template compiles, the build SHALL print one
line per dependency naming both versions and SHALL go on. It SHALL fail
only when the product's lock does not resolve, naming the dependency and
the `mix deps.get` to run.

#### Scenario: a patch drift builds {#platform/FR-320/S1}
- **GIVEN** a fixture product whose lock has `rewrite` 1.3.1 and `phoenix` 1.8.17, and a framework checkout whose lock has 1.3.0 and 1.8.16
- **WHEN** the template builds
- **THEN** it exits 0, compiles `rewrite` 1.3.1, and prints both versions of each

#### Scenario: an unresolved lock names the fetch {#platform/FR-320/S2}
- **GIVEN** the product of S1 with `deps/rewrite` missing
- **WHEN** the template builds
- **THEN** it fails naming `rewrite` and `mix deps.get`

### Requirement: `platform/FR-250` - a generated organization-scoped resource carries the derived policy

`LagrangeGen.Resources.Scoped` SHALL write a resource of scope `organization`
with the `Lagrange.Resource` extension and a `tenant_isolation` block, so
that the row-level security policy of `platform/FR-078`, derived on its
multitenancy attribute `organization_id` by `platform/FR-248`, appears in the
migration and the snapshot `mix ash.codegen` writes for it. The block SHALL
declare `isolated?(:by_check)` with a reason naming the member and role
checks. A resource of scope `account` SHALL be written as before. The
`lagrange_gen` suite SHALL generate an organization-scoped sample, compile it
and read the snapshot of its table, and SHALL fail when the generated
resource lacks the extension.

#### Scenario: the template names the extension and the isolation {#platform/FR-250/S1}
- **WHEN** a plan with an organization-scoped entity is rendered
- **THEN** the entity's resource declares `extensions: [Lagrange.Resource]`, `strategy :attribute` on `organization_id`, and a `tenant_isolation` block with `isolated?(:by_check)` and a non-blank reason
- **AND** the file compiles with its domain and repo and passes the extension's verifiers

#### Scenario: the generated snapshot carries the policy {#platform/FR-250/S2}
- **GIVEN** the sample of S1 compiled
- **WHEN** the migration generator writes its snapshot
- **THEN** the snapshot's custom statements hold the `lagrange_tenant_policy` statement on `organization_id`
- **AND** the generated migration creates the policy and its `down` drops it

#### Scenario: a template without the extension fails the sample {#platform/FR-250/S3}
- **GIVEN** a template that writes the organization resource without `Lagrange.Resource`
- **WHEN** the sample test of S2 runs
- **THEN** it fails, naming the missing policy in the snapshot

#### Scenario: an account-scoped resource is unchanged {#platform/FR-250/S4}
- **WHEN** a plan with an account-scoped entity is rendered
- **THEN** its resource has no `Lagrange.Resource` extension, no `tenant_isolation` block and no policy statement

### Requirement: `platform/FR-251` - a generated application depends on the library that provides the extension

`LagrangeGen.dependencies/0` SHALL list `lagrange_resource`, vendored beside
`lagrange_app`, so that a generated resource naming `Lagrange.Resource`
resolves in the application's own build. `lagrange_app` SHALL NOT gain a
dependency on `lagrange_resource` or on `lagrange_gen`.

#### Scenario: the scaffold lists the library {#platform/FR-251/S1}
- **WHEN** `LagrangeGen.dependencies/0` is read
- **THEN** it holds a `lagrange_resource` entry with a vendored path, and `lagrange_app`'s `mix.exs` lists no `lagrange_resource` dependency

### Requirement: `platform/FR-278` - the pushed-ref check reads the remote whatever git configuration it inherits

The pushed-ref check of `platform/FR-272` SHALL list the branches and tags
of the pin's `git:` URL with every `GIT_CONFIG_COUNT` redirect it
inherits cleared, so a run started by another `mix lagrange.upgrade`
(the hand-off) reads the same remote as the run that started it.

#### Scenario: a handed-off run accepts the remote's main {#platform/FR-278/S1}
- **GIVEN** the fixture product of `platform/FR-272/S2`, and the task started as a child process whose environment sets `GIT_CONFIG_COUNT=1`, `GIT_CONFIG_KEY_0=url.<checkout>.insteadOf` and `GIT_CONFIG_VALUE_0=<remote>`, where the checkout holds C on no branch
- **WHEN** `mix lagrange.upgrade C --handed-off` runs in that child
- **THEN** it exits 0, the pin names C, and the output holds no "is on no branch or tag"

### Requirement: `platform/FR-317` - a raise lane moves one pin and hands on only a green lane

`mix lagrange.loop raise DEP [--to SHA]`, run in a consumer's checkout,
SHALL raise the consumer's pin of the git dependency DEP to SHA, by
default the dependency's target: the commit of `green` on the dependency's
internal mirror the estate names (on the dev server the bare repository
under `/srv/git`, the remote `dev1`), never a public host such as GitHub,
or of `main` when that mirror has no `green`. A pin whose `git:` URL names
another host SHALL have that URL moved, in the same `raise` step, to the
URL the estate gives for the internal mirror. It SHALL work in a new lane worktree on the branch
`lane/pin-DEP-SHORT` (SHORT the first 8 characters of SHA) cut from the
consumer's base tip, and SHALL run four steps in this order: `raise`,
which moves the `ref:` of DEP in the root `mix.exs` and the DEP line of
`mix.lock` together to SHA, through `mix lagrange.upgrade SHA` when DEP is
`lagrange` (`platform/FR-075`, `platform/FR-130`) and through `mix
deps.update DEP` otherwise; `deps.get`; `precommit`, the consumer's commit
gate; and `hand`. When every step passes it SHALL commit the lane once,
with the trailer `Pin-Raise: DEP OLD..SHA`, and hand it on: push it to the
consumer's mirror as `PREFIXpin-DEP-SHORT` when the consumer sets the
intake prefix of `coding-loop/FR-599`, else enqueue the lane branch in the
consumer's land queue. When a step fails it SHALL commit nothing and hand
nothing on, SHALL leave the consumer's base branch, `mix.exs` and
`mix.lock` as they were, SHALL remove the lane worktree and its branch,
and SHALL keep one open inbox item keyed `pin-raise:DEP` that names SHA,
the first failing step and the last lines of its output; a raise of DEP
that passes SHALL close that item. Before any step, writing nothing, it
SHALL refuse a SHA that is not a descendant of the pinned commit, and a
DEP the root `mix.exs` does not pin by a git `ref:`, naming the pin and
the form of `platform/FR-271`. The steps of `mix lagrange.upgrade` SHALL
be reported under their own names, so the first failing step of a
Lagrange raise may be an upgrader.

#### Scenario: a green raise is handed to the train {#platform/FR-317/S1}
- **GIVEN** a fixture consumer with a bare mirror whose `main` pins commit A of a bare fixture dependency, the dependency's mirror with `green` at G, a descendant of A, intake prefix `train/` and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise dep` runs in the consumer
- **THEN** the consumer's mirror holds `train/pin-dep-` and G's first 8 characters, whose one new commit changes only `mix.exs` and `mix.lock` to G and carries `Pin-Raise: dep A..G`, the consumer's `main` is unchanged, and no `pin-raise:dep` item is open

#### Scenario: a red precommit keeps the old pin and names the step {#platform/FR-317/S2}
- **GIVEN** the consumer of S1 and a stub precommit that prints `1 test failed` and exits 1
- **WHEN** the raise runs, and then runs again
- **THEN** the consumer's mirror holds no new branch, its `main` still pins A in `mix.exs` and `mix.lock`, the lane worktree and branch are gone, and one `pin-raise:dep` item names G, step `precommit` and `1 test failed`; after the second run there is still one item, and a later run with a precommit that exits 0 closes it

#### Scenario: a consumer without an intake enqueues the lane {#platform/FR-317/S3}
- **GIVEN** the consumer of S1 with no intake prefix
- **WHEN** the raise passes
- **THEN** the consumer's land queue holds one entry for `lane/pin-dep-` and G's first 8 characters, and nothing was pushed to the consumer's mirror

#### Scenario: a target that is not ahead or a pin that is not a ref is refused {#platform/FR-317/S4}
- **GIVEN** the consumer of S1, once with `--to` a commit that is not a descendant of A, and once with the dependency declared by `path:`
- **WHEN** the raise runs
- **THEN** each exits non-zero before any step, naming the pin, and in the second case the `ref:` form; no worktree, branch or item exists

#### Scenario: a dependency without green is raised to its main {#platform/FR-317/S5}
- **GIVEN** the consumer of S1 whose dependency's mirror has no `green` and whose `main` is at M, a descendant of A
- **WHEN** `mix lagrange.loop raise dep` runs with no `--to`
- **THEN** the handed lane pins M and its trailer reads `Pin-Raise: dep A..M`

#### Scenario: a Lagrange pin is raised through the upgrade {#platform/FR-317/S6}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: URL, ref: A)}` with `LAGRANGE_PATH` unset, a fixture framework mirror whose `green` is G, and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise lagrange` runs
- **THEN** the handed lane's `mix.exs` reads `lagrange_source(git: URL, ref: G)`, its `mix.lock` names G, and the reported steps hold the upgrade's `pin` and `precommit` steps before `hand`

#### Scenario: a pin to a public host is raised from the internal mirror {#platform/FR-317/S7}
- **GIVEN** a fixture product whose root pin is `{:lagrange, lagrange_source(git: PUBLIC, ref: A)}`, PUBLIC a bare fixture repository standing for GitHub whose `main` is A, an estate naming the internal mirror INTERNAL for `lagrange`, INTERNAL's `main` 323 commits past A with `green` at G, and a stub precommit that exits 0
- **WHEN** `mix lagrange.loop raise lagrange` runs with no `--to`
- **THEN** the handed lane's `mix.exs` reads `lagrange_source(git: INTERNAL, ref: G)`, its `mix.lock` names INTERNAL and G, its trailer reads `Pin-Raise: lagrange A..G`, and PUBLIC was never fetched

### Requirement: `platform/FR-322` — a hand-started child an extension contributes is reported with that extension

The shape findings SHALL report each child of a product's `Application` children list whose module an installed package's `default:` or `always:` extension returns from `children/1`. The finding SHALL name the file, the line, the child and the extension. It SHALL say whether the product's `extensions` section lists that extension. A recorded `departure` for the child SHALL NOT silence the finding unless the section names the extension under `leaves_out`. The finding SHALL NOT stop compilation, the boot or the upgrade.

#### Scenario: a kit child started by hand {#platform/FR-322/S1}
- **GIVEN** a fixture product whose web application starts `LagrangeWeb.IdentityAnnouncement`, records a departure for it, and whose `extensions` section does not list `LagrangeWeb.Extension`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** one finding names the application file and line, `LagrangeWeb.IdentityAnnouncement` and `LagrangeWeb.Extension`, and says the section does not list the extension

#### Scenario: a kit left out on purpose {#platform/FR-322/S2}
- **GIVEN** the same product with `LagrangeWeb.Extension` under `leaves_out`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs over it
- **THEN** it reports nothing for `LagrangeWeb.IdentityAnnouncement`

### Requirement: `platform/FR-323` — the studio account backfill is an operator command

The kernel SHALL declare `operators.backfill_studio_accounts` as an operator command that runs `Lagrange.Operators.Commands.backfill_studio_accounts/0`, so that `mix lagrange.op` and `Lagrange.Platform.Release.op/2` run it and print its line.

#### Scenario: the backfill runs by name {#platform/FR-323/S1}
- **GIVEN** an operator with no studio account
- **WHEN** `mix lagrange.op operators.backfill_studio_accounts` runs
- **THEN** the operator has a studio account in the house tenant and the task prints the command's line

### Requirement: `platform/FR-212` - an upgrade notice says how many calls its line holds

An upgrade notice that names a call site SHALL say how many matching calls the line holds when it holds more than one.

#### Scenario: two calls on one line {#platform/FR-212/S1}
- **GIVEN** a product file with two calls of the retargeted function on one line
- **WHEN** the upgrade runs
- **THEN** one notice names that line and says it holds 2 calls

### Requirement: `platform/FR-152` - an effect's attempts live on its job

An effect's attempt count, errors and outcome SHALL be recorded on the
job that runs it and nowhere else. The outbox SHALL keep one receipt per
tenant, effect name and key, marked done when an attempt succeeds; a
receipt done for one tenant SHALL NOT suppress the same effect and key
for another tenant. A job whose
receipt is already done SHALL finish without running the effect.

#### Scenario: a failing effect {#platform/FR-152/S1}
- **GIVEN** an effect declared with 3 attempts whose target fails each time with `:timeout`
- **WHEN** the action commits and the queue drains
- **THEN** the effect's job is discarded with 3 attempts and an errors list naming `:timeout`, its receipt is not done, and no other row holds an attempt count

#### Scenario: a second recording after success {#platform/FR-152/S2}
- **GIVEN** an effect whose receipt for key `k1` is done
- **WHEN** an action records the same effect with key `k1` again and the queue drains
- **THEN** the target is not called again

#### Scenario: a duplicate job {#platform/FR-152/S3}
- **GIVEN** two jobs for one effect and key, the first of which succeeds
- **WHEN** the second runs
- **THEN** it completes without calling the target

#### Scenario: one key in two tenants {#platform/FR-152/S4}
- **GIVEN** tenant A's done receipt for effect `notify` and key `k1`
- **WHEN** tenant B records `notify` with key `k1` and the queue drains
- **THEN** the target is called once for tenant B

### Requirement: `platform/FR-153` - an operator retries an effect through its job

An effect's receipt SHALL show its job's state, attempts and last error.
The receipt's retry and discard, which the operator's effect page calls,
SHALL act on the job. No other retry path for an effect SHALL exist.

#### Scenario: retry a discarded effect {#platform/FR-153/S1}
- **GIVEN** the discarded job of `platform/FR-152/S1` and a target that now succeeds
- **WHEN** an operator retries the receipt and the queue drains
- **THEN** the job is completed, and the receipt is done and shows the job's state as completed

#### Scenario: discard a retrying effect {#platform/FR-153/S2}
- **GIVEN** an effect job in the retrying state
- **WHEN** an operator discards the receipt
- **THEN** the job is cancelled, the receipt stays not done, and the queue runs no further attempt

### Requirement: `platform/FR-243` - every generated form takes its classes from one module

Every operation form the generator writes SHALL take the class of its
form, labels, inputs, selects, textareas, checkboxes, buttons and errors
from one module of the application, `lib/<app>_web/form_style.ex`. The
generator SHALL write that module once, with every class empty, and
SHALL NOT overwrite it afterwards. A hidden input SHALL carry no class.

#### Scenario: a class set once reaches every form {#platform/FR-243/S1}
- **GIVEN** a generated application whose style module gives each part a class
- **WHEN** a create form and an update form are rendered, on a live page and on a plain page
- **THEN** every visible label, input, select, textarea, checkbox, button and form carries its part's class, and no hidden input carries a class

#### Scenario: the build writes the module once {#platform/FR-243/S2}
- **GIVEN** a plan with one entity and one operation
- **WHEN** it is built, the style module is edited, and a second operation is generated
- **THEN** the style module is the edited one, and both forms read their classes from it

### Requirement: `platform/FR-244` - an operation's inputs are written once

The generated dispatcher SHALL name each operation's inputs once, in its
operations list, and every clause that runs the operation and the
operation's generated test SHALL read them from that list.

#### Scenario: the dispatcher holds one list {#platform/FR-244/S1}
- **GIVEN** a plan with one create operation of two inputs
- **WHEN** it is built
- **THEN** the literal list of the two inputs appears once in the dispatcher, and the create clause reads it through `inputs/1`

#### Scenario: a field added in one place saves {#platform/FR-244/S2}
- **GIVEN** the application of S1, with a third input added by hand to the operation's entry and its form
- **WHEN** the form is submitted with all three inputs filled
- **THEN** the saved row holds the third value, and the generated test names no inputs of its own

### Requirement: `platform/FR-339` - an extension fails apart from the platform and the others

The platform SHALL run each extension's children under a supervisor of that
extension's own, with its own restart intensity. When an extension's
supervisor gives up, the platform SHALL start it again after a delay and
SHALL log it, and the platform's own processes and the other extensions'
SHALL go on. A supervisor that cannot start at boot SHALL stop the boot. A
process the platform starts SHALL run under a heap bound the product may set
or turn off, and a process over it SHALL be ended and logged.

#### Scenario: a crash loop stays in its extension {#platform/FR-339/S1}
- **WHEN** one extension's child crashes faster than its supervisor allows
- **THEN** the platform's supervisor, the repo and another extension's children keep their processes

#### Scenario: the extension comes back {#platform/FR-339/S2}
- **WHEN** an extension's supervisor gave up and the cause is gone
- **THEN** the extension's children run again without a restart of the node

#### Scenario: a child that cannot start at boot stops the boot {#platform/FR-339/S3}
- **WHEN** an extension's child refuses to start at boot
- **THEN** the platform's start fails and names the extension

#### Scenario: a growing process is ended alone {#platform/FR-339/S4}
- **WHEN** a process the platform started grows past the bound
- **THEN** that process ends and its supervisor starts another

### Requirement: `platform/FR-349` - a failed upgrade leaves the product's tree as it found it

When any step of `mix lagrange.upgrade` fails, including a step after the
upgraders and a step of a handed-off run, the task SHALL save the tree it
wrote as a commit under `refs/lagrange/upgrade/<new8>`, SHALL put every
tracked and untracked file of the product back as it was when the run
started, SHALL remove each file the run added, SHALL fetch `deps/lagrange`
at the old pin, and SHALL print each restored path and the ref. Ignored
files other than `deps/lagrange` SHALL be left as they are.

#### Scenario: a red precommit after the rewrites {#platform/FR-349/S1}
- **GIVEN** a fixture product with a generated `site.yml` and an untracked file of its own, and a new ref whose `precommit` fails
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** it exits non-zero, `git status --porcelain` is what it was before the run, the untracked file is unchanged, and `refs/lagrange/upgrade/<new8>` holds the rewritten `site.yml`

#### Scenario: a file the run added is removed {#platform/FR-349/S2}
- **GIVEN** the product of S1 and an upgrader that adds `lib/new.ex` and then fails
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** `lib/new.ex` is gone, and the output names it and the ref

#### Scenario: a passing upgrade keeps its work {#platform/FR-349/S3}
- **GIVEN** the product of S1 and a new ref whose steps all pass
- **WHEN** `mix lagrange.upgrade` runs to the new ref
- **THEN** the rewritten `site.yml` is in the tree and no `refs/lagrange/upgrade/` ref exists

### Requirement: `platform/FR-240` - a page the plan marks for members sends a signed-out visitor to sign-in

A page whose plan entry says `"access": "members"` SHALL send a
signed-out visitor to `/sign-in`, in either render, and SHALL bring
them back to that page once they sign in. Sign-in, sign-up and every
page the plan does not mark for members SHALL stay open to a signed-out
visitor. A plan with a members' page SHALL have accounts.

#### Scenario: a visitor opens a members' page {#platform/FR-240/S1}
- **GIVEN** a generated application whose plan marks `/` for members and `/about` public
- **WHEN** a signed-out visitor opens `/`, and then signs in
- **THEN** the first response redirects to `/sign-in`, and after signing in the person lands on `/`

#### Scenario: open pages stay open {#platform/FR-240/S2}
- **GIVEN** the application of S1
- **WHEN** a signed-out visitor opens `/about`, `/sign-in` and `/sign-up`
- **THEN** each is served at its own address

#### Scenario: a live members' page {#platform/FR-240/S3}
- **GIVEN** the application of S1 with `/` rendered live
- **WHEN** a signed-out visitor mounts `/`
- **THEN** the mount redirects to `/sign-in`

#### Scenario: a members' page brings accounts {#platform/FR-240/S4}
- **GIVEN** a plan with no accounts item and no account-scoped entity, and one page marked for members
- **WHEN** the plan is read
- **THEN** it has accounts

### Requirement: `platform/FR-241` - the generated pages test expects a members' page at sign-in

The generated pages test SHALL expect a signed-out visitor at each
members' page to land on `/sign-in`, and at every other page to land on
its own address.

#### Scenario: a members' home page {#platform/FR-241/S1}
- **GIVEN** the plan of `platform/FR-240/S1`
- **WHEN** the rendered pages test's `@paths` are followed through the rendered router as a signed-out visitor
- **THEN** it expects `/about` at `/about` and `/` at `/sign-in`, and each path lands where it expects

### Requirement: `platform/FR-381` - a pin bump carries the product's skill copies

WHEN the product holds `.gatehouse/skills.json`, `mix lagrange.upgrade` SHALL run `mix gatehouse.openspec.skills` for the agents whose folders the record names, at the new pin and before `precommit`, so the copies the product keeps land in the same commit as the pin. A copy edited by hand SHALL fail the step, and with it the upgrade. A product without the record SHALL have no such step.

#### Scenario: a bump refreshes the recorded copies {#platform/FR-381/S1}
- **GIVEN** a product whose `.gatehouse/skills.json` records files under `.claude/skills` and `.agents/skills`
- **WHEN** `mix lagrange.upgrade REF` runs
- **THEN** `gatehouse.openspec.skills` runs once with `--agents agents,claude` at the new pin, before `precommit`

#### Scenario: a product without copies has no such step {#platform/FR-381/S2}
- **GIVEN** a product without `.gatehouse/skills.json`
- **WHEN** `mix lagrange.upgrade REF --dry-run` runs, and again with the record in place
- **THEN** the first plan does not name `gatehouse.openspec.skills` and the second does
