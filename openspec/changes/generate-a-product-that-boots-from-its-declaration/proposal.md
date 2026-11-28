## Why

A new product is copied from an old one, leaks included. Reelsberry, the
smallest product, hand-wrote about 2,400 lines before its first green
`mix prepush` for about 710 lines of its own logic: about 1,100 lines of
repo, release, endpoint, router, layouts, Phoenix's 505-line
`core_components.ex` beside the shell's own, 155 config lines, 233 lines
of three `mix.exs`, 51 lines of `.gatehouse.exs`, about 1,126 lines of ops
scaffolding and 220 lines of framework migrations (4 of its 6
migrations, 220 of 301 lines; one, `20261029130000_move_jobs_to_the_outbox_worker.exs`,
only renames a framework worker). `mix lagrange_gen.new`
(`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex`) writes a
tenant application, not a product, so none of this is generated.

Each resource repeats a 6-7 line header with four framework names:
`use Ash.Resource, domain:, data_layer: AshPostgres.DataLayer,
authorizers: [Ash.Policy.Authorizer], extensions: [Lagrange.Resource,
Lagrange.Resource.TenantOwned]` plus `fragments: [Lagrange.Resource.PlatformRepo]`.
Axonn repeats it on 80 resources. RESHER already writes one line,
`use Resher.Resource`, and its 73 open changes are worded that way.

Products start framework processes by hand. Axonn starts five, each a
recorded departure in its `product.ex`: `LagrangeWeb.IdentityAnnouncement`
(product.ex:136, axonn_web/application.ex:22), `LagrangeWeb.Auth.Throttle.Counter`
(:145, :25), `LagrangeWeb.InternalEndpoint` (:148, :33),
`Lagrange.ModelAccess.Cli.Grants` (:119, axonn/application.ex:51) and
`LagrangeAdminWeb.AtlasLive.Feed` (:124, axonn_admin/application.ex:20),
while `Lagrange.Platform.tree/3` already gathers extension children
(`packages/lagrange_kernel/lib/lagrange/platform.ex:100`).

Wiring is stated twice. The product name goes in `config :lagrange_kernel,
product:` and in the platform child, and `same_product!/1` raises when
they differ (`platform.ex:41-50`), a rule that can only fail. The domain
list is config and a child option (`platform.ex:36`). Reelsberry merges
its Oban queues through `Lagrange.Platform.oban_config/2` in its
`application.ex:23`. Its `connection.ceiling` holds 10 framework keys
against a design target of 8.

## What Changes

- **`mix lagrange.new <name>` writes a product.** The declaration, one
  application child, the router macros, the shell's components, a gate
  preset, ops through `lagrange.host`, and CI. It replaces copying.
- **`use Lagrange.Resource.Tenant, domain: X`** gives a tenant resource
  its data layer, policy authorizer, `TenantOwned`, `PlatformRepo` and
  row security in one line, with mechanisms as opt-in options.
- **The platform starts its own processes.** The web kit, admin kit and
  model access extensions contribute four of the children above through
  the extension `children` already gathered; the admin endpoint starts
  when the admin extension is declared. Agents are optional: the atlas
  feed comes from the extension of `lagrange_engine_admin`, only when the
  product lists it.
- **Wiring has one source.** `{Lagrange.Platform, []}` reads the product
  from config; `:product` as a child option goes. Domains come from the
  product's OTP app. Oban queues are declared in the product DSL and
  merged by the platform; `oban_config/2` leaves product code.
- **Framework migrations ship with the framework.** `mix ash.migrate`
  runs Lagrange's own migration path before the product's, so a
  framework schema change or job rename is no product migration. A
  dropped column takes two framework releases: stop writing it, then
  drop it.

## Non-Goals

- Generating a product's domain logic. The generator writes the shape;
  `lagrange_gen.gen.*` tasks stay for entities and pages.
- ERP mechanisms (posted documents, ledgers, print forms). They stay in
  RESHER until a second consumer exists; the tenant `use` only leaves an
  option slot for them.
- Shipping gate tooling into products. `keep-one-copy-of-the-tooling` owns
  that. The gate preset is defined by `run-fewer-quieter-gates-within-a-budget`;
  the generator only writes its one line.

## Metric

- Hand-written lines before the first green `mix prepush` of a new
  product: about 2,400 today; target 200 or fewer. Wall time from
  `new` to green recorded as `MEASURED`.
- Resource header: 6-7 lines and 4 framework names today; target 1 line
  and 1 name.
- Framework children in a product's supervision trees: 5 in Axonn today;
  target 0. Axonn departures: 23 today; target 18 or fewer.
- Framework config keys in Reelsberry's `connection.ceiling`: 10 today;
  target 6 or fewer.
- Framework-driven lines in product migrations: 220 of 301 in
  Reelsberry today; target 0 for changes after this one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-147` to `platform/FR-150`.
- `tenancy`: adds `tenancy/FR-034`.

## Impact

- `packages/lagrange_gen`: `mix lagrange.new` and its templates.
- `packages/lagrange_resource`: `Lagrange.Resource.Tenant`.
- `packages/lagrange_kernel`: `Lagrange.Platform` child options, the
  product DSL's queues, the framework migration path.
- `packages/lagrange_web_kit`, `lagrange_admin_kit`, `lagrange_model_access`
  and `lagrange_engine_admin`: extension children.
- `Lagrange.Product.Upgrade`: steps that drop the child option, the
  `oban_config/2` call and the hand-started children.

## Consumers

- Reelsberry: drops the child's `product:` and `domains:`, its
  `oban_config/2` call, and later headers; the upgrader rewrites them.
  Cost: one upgrade. Escape hatch: a child option still overrides a
  derived default for a product with two OTP apps.
- Axonn: five children and five departures leave, 80 headers may move
  to the one-line `use` by the upgrader. Cost: one upgrade and a review
  of its admin endpoint start.
- RESHER: `Resher.Resource` can become a thin `use Lagrange.Resource.Tenant`
  with its own options. Cost: none until it moves.
