## Context

Axonn's `run-simple-projects-on-the-platform` (design D21 and D7) sets
eleven rules for a compact core:

1. End-to-end: a mechanism lives at the end that needs it.
2. Mechanism, not policy: the core offers mechanisms; products choose.
3. A narrow waist: few interfaces, each versioned.
4. Capabilities scoped to one tenant: a handle reaches one tenant.
5. A contract suite at every extension point.
6. Generalize at the second real user, or when rule 1 places it in the
   core; otherwise it incubates in its product (ADR 0012, ADR 0013).
7. Hyrum's law: a declared public surface; the rest is internal.
8. Nothing derived is written twice.
9. Fitness functions: each rule has a gate.
10. Bulkheads: a supervision tree per extension.
11. A version and a deprecation window per extension point.

This design audits Lagrange at `main` 4ed134ad5 against them. All paths
are repository-relative. Counts come from `git grep` and awk at that commit.

## Goals / Non-Goals

Goals: an inventory a follow-up can act on; each rule adopted with its
enforcement; the list of operator decisions; one follow-up change per
split.

Non-goals: code changes; re-deciding what `split-the-core-from-the-agent-studio`
and `take-the-product-name-out-of-the-packages` already decided.

## Decisions

### D1. Inventory

Roles: **core** (a mechanism every product may use), **product** (a
product concern that moves out), **ext** (an optional extension or an
own-package candidate), **tool** (development tooling).

| Package | `lib` lines | Role | Users | Notes |
|---|---|---|---|---|
| resource | 6,477 | core | all | holds `Lagrange.Extension`, `Lagrange.Env` |
| kernel | 37,841 | core, with product parts | all | studio naming; 4.3k-line upgrader |
| billing | 5,347 | core | Axonn, Reelsberry | Stripe calls delegate to payments |
| storage | 6,679 | core | Axonn, Reelsberry | old `.axonn` paths |
| platform | 0 | remove | none by `lib` | dependency-only compatibility package |
| engine | 55,675 | ext | Axonn, Reelsberry | product-word gate exists |
| model_access | 12,734 | ext | Axonn, Reelsberry | hosts `Lagrange.Platform.Ports.*` |
| observability | 5,432 | ext | Axonn, Reelsberry | runtime edges to engine, billing |
| hosting | 33,151 | core + product | Axonn | decision point 2027-02-05 |
| admin_kit | 13,235 | ext, with product parts | Axonn | agent pages planned for `lagrange_engine_admin` |
| web_kit | 9,653 | product (returns to Axonn later) | Axonn, Reelsberry | `Interaction` is studio data |
| payments | 4,003 | ext | Axonn | provider behaviour, no contract suite |
| ai | 783 | ext | Axonn | installer needs `lagrange_gen` |
| site, browser, canvas, live_optimistic | 6,706 | ext | Axonn only | rule 6: one user each |
| test_kit | 6,403 | core (test) | all | old names in fixtures |
| test_kit_web | 0 | remove or fold | Axonn | test files only |
| app | 3,849 | product, moves to Axonn | Axonn | decided in Axonn |
| gen | 13,515 | product, moves to Axonn | Axonn, Reelsberry | upgrade tasks stay as tooling |
| host | 7,392 | tool | Axonn | host playbooks |
| gatehouse, gatehouse_openspec, loop | 101,410 | tool | all | clean of product names |

Extension points (rules 3, 5, 10, 11):

| Point | Callbacks | Contract suite | Version | Own tree |
|---|---|---|---|---|
| `Lagrange.Extension` (`packages/lagrange_resource/lib/lagrange/extension.ex`) | 19 | no | no | no |
| `Engine.Workspace` | 41 | yes, `packages/lagrange_engine/test_kit/lagrange/test_kit/conformance/workspace.ex` | no | n/a |
| `Engine.Harness` (`packages/lagrange_engine/lib/lagrange/engine/harness.ex:38-39`) | 37 | no | yes | n/a |
| `Engine.Models` | 24 | no | no | n/a |
| `Engine.Store`, `Engine.Tenants` | - | yes, test env only | no | n/a |
| `Flow.Step` (`packages/lagrange_engine/lib/lagrange/engine/flow/step.ex:65`), `Tool` (`packages/lagrange_engine/lib/lagrange/engine/tool.ex:13`) | - | yes | yes | n/a |
| `Lagrange.Platform.Ports.Hosting` (`packages/lagrange_model_access/lib/lagrange/model_access/platform_ports/hosting.ex:13-44`) | 23 | yes, test env only | no | n/a |
| `LagrangePayments.Provider` | 17 | no, tests per provider | no | n/a |
| `Tenancy.Lifecycle` | 15 | no | no | n/a |
| kernel `Webhooks.Inbound`, `Integrations.Provider`, `Notification.Channel`, `Notification.Sender`, `Outbox.Listener`, `Verification.Resolver` | - | no | no | n/a |
| hosting `Product`, `Prover`, `Walker`, `Routing.Targets`, `Sandboxes` | - | no | no | n/a |
| `LagrangeMedia` provider | - | yes, `ProviderCase` | no | n/a |

The engine conformance kit is wrapped in `if Mix.env() == :test`
(`packages/lagrange_engine/test_kit/lagrange/test_kit/conformance/ports.ex:1`), so a
product cannot run it against its own adapter.

Violations by rule:

- **Rule 1, end-to-end.**
  `packages/lagrange_hosting/lib/lagrange/hosting/payment_webhook.ex` runs Stripe
  webhooks inside hosting; `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:15` is a second Stripe
  client. `packages/lagrange_hosting/mix.exs:80` takes `lagrange_app` at runtime for one
  line, `packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex:39`. `packages/lagrange_kernel/mix.exs:126` takes `lagrange_host`
  for one Mix task, `packages/lagrange_kernel/lib/mix/tasks/lagrange.host.playbook.ex`.
  `Lagrange.Platform.Ports.*` live in model_access's directory.
- **Rule 2, mechanism not policy.** Product routes and words in core:
  `packages/lagrange_kernel/lib/lagrange/accounts/notification/mail.ex:58`
  (`/workspace/studio?...`); passkey relying party `:studio` at
  `packages/lagrange_kernel/lib/lagrange/accounts.ex:51`, `packages/lagrange_kernel/lib/lagrange/accounts/passkey.ex:124`, `packages/lagrange_kernel/lib/lagrange/accounts/user.ex:161`;
  `Operators.Changes.ProvisionStudioAccount` and
  `packages/lagrange_kernel/lib/lagrange/operators/commands.ex:32-33`, `packages/lagrange_kernel/lib/lagrange/operators/operators.ex:235`;
  `packages/lagrange_web_kit/lib/lagrange_web/interaction.ex` (859 lines, line 5 and
  184-186) holds Studio's interaction list as data;
  `packages/lagrange_admin_kit/lib/lagrange_admin_web/customer_origins.ex:20-22`
  (`studio`, gallery, template, poster). Hosting writes `AXONN_DB_*` and
  `AXONN_SECRET_KEY_BASE` (`packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:255-260`), `AXONN_AI_*`
  (`packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex:64,76`), `axonn.yaml` (`packages/lagrange_hosting/lib/lagrange/hosting/declaration.ex:27`) and
  `"axonn_project"` metadata (`packages/lagrange_hosting/lib/lagrange/hosting/payment_webhook.ex:236`); see also
  `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex:34,86`, `packages/lagrange_hosting/lib/lagrange/hosting/application_secret.ex:25`,
  `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex:253,272,360`, `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex:18`,
  `packages/lagrange_hosting/lib/lagrange/hosting/routing/verify.ex:28`. Old paths: `packages/lagrange_gen/lib/lagrange_gen/plan.ex:15`,
  `packages/lagrange_storage/lib/lagrange/storage/repository/write.ex:42,54-57`,
  `packages/lagrange_storage/lib/lagrange/storage/repository/merge.ex:26`. Telemetry prefix `"axonn."` at
  `packages/lagrange_engine/lib/lagrange/tracing/egress.ex:10,204`. Others:
  kernel `packages/lagrange_kernel/lib/lagrange/passkeys/strategy/plug.ex:20`, `packages/lagrange_kernel/lib/lagrange/platform_drain.ex:42`; web_kit
  `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex:68`, `packages/lagrange_web_kit/lib/lagrange_web_kit/serving.ex:5,18`;
  model_access `packages/lagrange_model_access/lib/lagrange/model_access/tool_names.ex:9`; test_kit `packages/lagrange_test_kit/lib/lagrange_test_kit/bucket.ex:13-50`,
  `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:36-42`, `packages/lagrange_test_kit/lib/lagrange_test_kit/owner.ex:279`; app `packages/lagrange_app/lib/lagrange_app/extensions.ex:22`; host
  `packages/lagrange_host/lib/lagrange_host/services_outdated.ex:54`. Per package, the word `studio` occurs in
  web_kit 159 times, kernel 73, engine 36, hosting 21, admin_kit 16 and
  storage 9.
- **Rule 3, narrow waist.** 54 extension-tier behaviours with 355
  callbacks; 95 extension-tier and 641 public-tier modules. Public
  modules: engine 109, hosting 107, kernel 92, gatehouse 61, web_kit 53.
  Nine `reaches` exceptions in `ops/layers.exs` (lines 31, 35, 39, 43,
  47, 51, 55, 115, 127), among them kernel upgrade files naming engine
  and web kit modules, a layer upward.
- **Rule 4, tenant-scoped handles.** `Lagrange.Engine.Store`
  (`packages/lagrange_engine/lib/lagrange/engine/store.ex:11-33`) takes global keys and a `tenant_id` argument;
  `Lagrange.Engine.Tenants` (`packages/lagrange_engine/lib/lagrange/engine/tenants.ex:13-21`) offers `active()`,
  `fetch(id)` and `operator_by_email` over all tenants; the Hosting port
  offers `live_sandboxes()` globally. Resource-level isolation is tested
  (`LagrangeTestKit.TenantIsolation`); handles are not.
- **Rule 5, contract suites.** Missing for every point marked "no" in
  the table above.
- **Rule 6, second user.** hosting, admin_kit, canvas, browser, site,
  payments, ai, app, host, test_kit_web and live_optimistic have one
  product user, Axonn. They stay only as declared incubating packages
  (ADR 0013) or move out.
- **Rule 7, declared surface.** The tiers exist and `api.snapshot`
  holds them. The public tier is wide where products are few: hosting
  has 107 public modules and one user.
- **Rule 8, nothing written twice.** Stripe base URL in
  `packages/lagrange_hosting/lib/lagrange/hosting/stripe_connect.ex:15` and
  `packages/lagrange_payments/lib/lagrange_payments/stripe.ex:22`; Stripe hosts in
  `packages/lagrange_hosting/lib/lagrange/hosting/known_hosts.ex:18` and `packages/lagrange_payments/lib/lagrange_payments/providers/stripe.ex:35`.
  Four clocks: `LagrangeApp.Clock`, `Lagrange.Engine.Clock`,
  `LagrangePayments.Clock`, `LagrangeTestKit.Clock`. Two env readers:
  `LagrangeApp.Env` and `Lagrange.Env` (`packages/lagrange_resource/lib/lagrange/env.ex`).
  Two health endpoints: `LagrangeApp.Health` (`/healthz`) and
  `LagrangeWeb.Plugs.Health` (`/health`). About 6.4k lines of upgraders
  in four packages: kernel `packages/lagrange_kernel/lib/lagrange/product/upgrade.ex` (1,202) and
  `upgrade/*.ex` (3,160), its Mix task (494), web_kit (246),
  `lagrange_gen.upgrade` (332), `lagrange.upgrade` (833), billing and
  storage (47 each).
- **Rule 9, gates.** See D3. `Gatehouse.Complexity` never blocks
  (`packages/gatehouse/lib/gatehouse/complexity.ex:32`); 23
  `complexity.ceiling` files exist with no per-package line or module
  budget.
- **Rule 10, bulkheads.** One tree for every extension
  (`packages/lagrange_kernel/lib/lagrange/platform.ex:37,100,112`); one Oban instance
  shared by all. `Lagrange.Tenancy.FairEngine` gives per-tenant fairness
  inside it, which is kept.
- **Rule 11, versions and windows.** Three versioned behaviours of 54.
  Deprecation windows only on functions (`@deprecated "... Removed after
  2026-12-31"` at `packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex:663`,
  `packages/lagrange_hosting/lib/lagrange/hosting/publish/migration_classifier.ex:11-19`, `packages/lagrange_kernel/lib/lagrange/platform_config.ex:98,104`,
  `packages/lagrange_resource/lib/lagrange/resource/config.ex:69,84`, `packages/lagrange_gen/lib/mix/tasks/lagrange.install.ex:6`).

### D2. The rules as Lagrange conventions

Each rule enters `docs/agents/conventions.md` with the check that holds
it. A rule with no check is marked `(unenforced)` until its gate lands.

| Rule | Convention | Enforcement |
|---|---|---|
| 1 | A package depends only on what its `lib` uses at runtime. | `ops/layers.exs` plus D3 `reaches` ceiling |
| 2 | No product word, route or list in a package. | D3 `product_names` |
| 3 | An extension point is a behaviour with a callback ceiling. | D3 `extension_points` (callbacks) |
| 4 | An extension-tier handle takes a tenant scope, not a tenant id. | contract suites of rule 5 assert it |
| 5 | Each extension-tier behaviour has a conformance kit a product can run. | D3 `extension_points` (suite) |
| 6 | A package with one product user is incubating or moves out. | `consumer_roots` in `./.gatehouse.exs:468`, D3 `package_budget` report |
| 7 | Every module declares a tier. | `api.snapshot`, existing |
| 8 | A fact is written once. | D3 `duplicates` (constants and module roles) |
| 9 | Every rule names its gate. | this table |
| 10 | An extension's children run under its own supervisor. | D3 `extension_points` (supervision) |
| 11 | An extension point declares `version/0`; a removal names a window. | D3 `extension_points` (version) |

CLAUDE.md:28 cites `package_surface` for "a package names no product".
The citation moves to `product_names` once that check lands; until
then it cites `old_names`, which is what holds it today.

### D3. Rule 9 gates

The gates go beside `package_surface`, not into it.
`Gatehouse.PackageSurface` checks how a package reads configuration
and exports (`packages/gatehouse/lib/gatehouse/package_surface.ex:2-13`);
names, budgets and extension points are other facts.

- **`product_names`.** Generalizes `old_names`
  (`ops/lib/gates/source_rules/old_names.ex`) from `~r/axonn/i` to a
  word list read from `.gatehouse.exs`: product names, `studio` in any
  case, product routes such as `/workspace/studio`, and the D7 product
  concepts. It scans `packages/*/lib`, `config` and `priv`. The kept
  reasons of `ops/lib/gates/source_rules/old_names.ex:23` stay; `ops/baselines/old_names.tsv` is
  its baseline. `engine_names_no_product_word`
  (`ops/lib/gates/source_rules/core.ex:9,17-19,324-329`) reads the same
  list and widens from AST atoms in the engine to strings and docs.
- **`package_budget`.** A blocking ceiling of `lib` lines and modules per
  package, kept in each package's `complexity.ceiling` and ratcheted
  down. `Gatehouse.Complexity` keeps measuring and stays non-blocking;
  the budget is the only blocking number.
- **`extension_points`.** For each extension-tier behaviour: it
  declares `version/0`, it has a conformance kit outside a
  `Mix.env() == :test` wrapper, its callback count is under a ceiling,
  and `Lagrange.Extension.children/1` is started under a supervisor
  named for the extension. Points that fail today go into a baseline
  that only shrinks.
- **`reaches` ceiling.** `ops/layers.exs` holds at most the nine
  exceptions it has; a new one fails.
- **`duplicates`.** Fails on a second definition of a listed constant
  (a provider base URL, a host list) or a second module with a listed
  role (clock, env reader, health plug). The list lives in
  `.gatehouse.exs`.

### D4. The secret salt

`packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:298` derives each tenant's secret with the salt
`"axonn secret_key_base "`. A rename changes every live secret. The
follow-up uses a dual read: new secrets derive with a neutral salt,
existing ones keep the old salt recorded per credential, and a rotation
moves them over. The row in `old_names.tsv` keeps the `persisted:`
reason until the rotation ends. Decided (task 1.1).

### D5. Placement of the new mechanisms

- **Oban drainer across tenant databases.** A kernel mechanism beside
  `Lagrange.Tenancy.FairEngine` and `put_dynamic_repo`: it drains each
  tenant database's jobs under a per-tenant concurrency limit.
- **Response cache.** A key of tenant, path and edit sequence; an entry
  is purged by a PubSub message on the tenant's edit topic. It needs an
  edit sequence, which no package has; the kernel owns it.

Both are in the core by rule 1. The drainer holds every tenant
database's connections and credentials; outside the core a product would
hold them all (rule 4). The cache decides which tenant receives which
response, with its key and purge from the request seam. Their first user
is Axonn's managed tier (task 1.9).

### D6. What stays decided elsewhere

- `split-the-core-from-the-agent-studio`: web kit shell and admin agent
  pages move; hosting's decision point of 2027-02-05 is brought forward
  by task 1.3.
- `take-the-product-name-out-of-the-packages`: the window rows of
  `old_names.tsv` end on 2026-12-31.
- `ship-conformance-kits-with-dsl-packages`: the shape of a conformance
  kit. The rule 5 follow-up reuses it.
- Axonn: `lagrange_gen` and `lagrange_app` leave; `lagrange.upgrade`,
  `upgrade_impact` and `restated_deps` stay as product tooling.

### D7. Vocabulary

Decided (tasks 1.10 to 1.13). `remove-confusing-names`
already decides `lagrange_fonts`, `lagrange_platform`, `lagrange_host`,
`Lagrange.Host` and the namespace-follows-package gate
(`platform/FR-095`). This section covers what it leaves open.

1. **Packages sit in the layer their definition names.** ADR 0008 keeps
   L0 libraries, L1 platform services and L2 framework, "what every
   agent pipeline needs". `ops/layers.exs` puts hosting, the web kit and
   the admin kit in `framework`, though no pipeline needs them and ADR
   0010 makes hosting the app builder's capability. After 1.3 and 1.4,
   hosting's routing, placements and credentials are platform services
   and the kits' product parts leave. Tooling that no product runtime
   loads (gatehouse, gatehouse_openspec, loop, the deploy package,
   test_kit, `lagrange_upgrade`) moves from `library` to a new `tooling`
   layer. `tenant_runtime` and `platform_client` go when `lagrange_gen`,
   `lagrange_app` and `lagrange_ai` leave.
2. **One word per extension concept.** Lines in `packages/*/lib` that
   name each word, network ports included: port 1,184, provider 1,015,
   extension 886, hook 372, adapter 247, seam 79, plugin 67. The
   glossary keeps four: an *extension point* is an extension-tier
   behaviour; an *extension* implements `Lagrange.Extension`; an
   *adapter* implements an extension point; a *provider* is an outside
   service and its adapter. `seam`, `plugin` and `port` for an interface
   leave the prose. Atoms and options a product already passes, such as
   `hooks:`, stay until a versioned point (1.8) deprecates them.
3. **A module root names its capability.** `Lagrange.Deliverables`, the
   `agents` capability, and `Lagrange.Tracing` live in the engine package
   under roots of their own. They become `Lagrange.Engine.Deliverables`
   and `Lagrange.Engine.Tracing`; the engine does not depend on
   observability, so tracing stays in the engine.
4. **One product-word gate.** Three gates count product words today:
   `old_names` (`ops/lib/gates/source_rules/old_names.ex`, the word
   `axonn`), `Ops.FrameworkVocabulary`
   (`ops/lib/framework_vocabulary.ex`, ten words with ceilings,
   `platform/FR-036`) and `engine_names_no_product_word`
   (`ops/lib/gates/source_rules/core.ex`). D3 `product_names` replaces
   the three with one word list and one baseline, and holds the retired
   words of item 2 as a second list (rule 8).
5. **A glossary.** A "Glossary" section in `docs/agents/conventions.md`,
   the place `docs/agents/domain.md` names for one: Lagrange, platform
   services, framework, product, tenant, project, environment, operator,
   scope, mechanism and the four words of item 2. "The core" means what
   ADR 0010 calls the platform core: the resource package and L1.
6. **Renames reach consumers once.** A rename of a module a product
   names costs Axonn and Reelsberry an upgrade (rule 7). Layer moves, the
   glossary and the gate touch no consumer and land now; module renames
   ride the upgrader of `remove-confusing-names` and, after it, the
   window of the repository split.

### Reuse record

| Candidate | Verdict |
|---|---|
| `ops/lib/gates/source_rules/old_names.ex` and `ops/baselines/old_names.tsv` | reused: `product_names` generalizes it |
| `ops/lib/gates/source_rules/core.ex` `engine_names_no_product_word` | reused: reads the shared word list |
| `Ops.FrameworkVocabulary` and `ops/baselines/framework_vocabulary.tsv` | reused: its words and ceilings join the `product_names` list (D7) |
| `Gatehouse.PackageSurface` | rejected as host: it checks configuration reads and exports, not names or budgets |
| `Gatehouse.Complexity` and `complexity.ceiling` | reused: the budget is a new blocking field in the same file |
| `Gatehouse.Graph` and `ops/layers.exs` | reused for the `reaches` ceiling and the dependency findings |
| `api.snapshot` moduledoc tiers | reused: the extension tier is the list of extension points |
| `ship-conformance-kits-with-dsl-packages` kit shape | reused for rule 5 |
| `Lagrange.Tenancy.FairEngine` | reused for the drainer |
| `Phoenix.PubSub` | reused for cache purges |
| `.gatehouse.exs` `consumer_roots` | reused for the rule 6 report |
| A new `lagrange_rules` package | rejected: the checks fit in `ops/` and gatehouse |

## Risks / Trade-offs

- Extending the name check to `studio` adds many baseline rows at once.
  The baseline only shrinks, so the gate is useful on day one.
- A blocking budget can stop a needed change. The ceiling is set at
  today's size, so only growth fails, and the fix names the split.
- Per-extension supervisors change restart behaviour: a crashing
  extension no longer restarts siblings, but the shared Oban instance
  still couples them. Separate Oban instances per extension are a
  later decision.
- The audit counts are not `MEASURED` rows; a follow-up records them.

## Migration Plan

1. Operator decisions (tasks section 1).
2. Gates with baselines (tasks section 3): nothing that passes today
   fails.
3. Splits (tasks section 4), each its own change, each shrinking a
   baseline.
4. When a baseline reaches zero, its rule loses `(unenforced)`.
