# Lagrange — project conventions

The detail behind the rules `openspec/config.yaml` injects: stack, layout, naming,
Elixir and web conventions. `openspec/principles.md` states what binds. Only
`config.yaml`'s `context:` and `rules:` reach every artifact prompt; rely on them
for what you cannot afford to miss.

Lagrange is the multi-tenant platform under products whose agents generate
designs and turn them into working full-stack applications. Further stacks arrive behind adapters
(Principle VI).

## Stack

| Layer | Choice |
|---|---|
| Platform runtime | Elixir umbrella |
| Domain | Ash Framework + AshPostgres |
| Web | Phoenix, Phoenix LiveView |
| Engine | Oban jobs; live run events over `Phoenix.PubSub` |
| Database | PostgreSQL everywhere — cloud and desktop, one engine |
| HTTP client | Req (`req_cassette` for recorded interactions) |
| Property testing | `stream_data` |
| Feature testing | `phoenix_test`, `phoenix_test_playwright` driver |

Pin exact versions in `mix.lock`; re-verify before bumping anything flagged fragile.

Service versions (Postgres, pgvector, pgbouncer, Caddy, mise, Garage, every
compose and Dockerfile image) are pinned once, in `services.env`, which
Ansible, compose, the Dockerfiles and the test kit read. A security fix
ships within 7 days, other patches monthly in one batch. Axonn's weekly
`services-outdated` job runs `mix services.outdated` (`lagrange_host`) and prints the lines
to paste when a pin is behind; then run its `service_pin_test.exs` and provision once.

## Where things live

```
openspec/
  config.yaml              # the injected seam: context + per-artifact rules
  principles.md            # product principles; read-only to an implementing agent
  specs/<capability>/      # SOURCE OF TRUTH — current behavior
  changes/<change-id>/     # proposals in flight
    proposal.md            #   why, scope, non-goals, assumptions
    contract.yaml          #   machine-checkable resource delta  ← agent CANNOT write
    specs/<cap>/spec.md    #   prose delta — residue only
    design.md              #   approach + Principle XI reuse record
    tasks.md               #   generated from contract.yaml
    scr/                   #   Spec Change Requests
  changes/archive/         # completed; the record of what shipped
  schemas -> ../packages/gatehouse_openspec/priv/openspec/schemas
  adr/                     # decisions that outlive their change
  questions/               # open clarifications
packages/gatehouse_openspec/priv/openspec/
  schemas/                 # artifact chains: lagrange, lagrange-minimal
  templates/               # scr.md, question.md
  principles.md            # process principles; read-only to an implementing agent
docs/agents/conventions.md # this file
```

## Writing a change

1. `openspec-explore` whenever anything is unclear; `openspec-propose` creates the folder.
2. Author `contract.yaml` first, then prose deltas for the residue only.
3. `design.md` carries the Principle XI reuse record for any general
   capability; zero candidates named is a failing record.

The clarification budget and the Non-Goals rule are in `config.yaml`'s `rules.proposal`.

### Write the SHALL in the body, not only in the header

`openspec validate --strict` warns when a requirement's RFC-2119 keyword
appears only in its `### Requirement:` header. Put a `SHALL` or `MUST`
sentence in the body too. (check: openspec validate)

⚠️ **Eleven archived requirements carry no RFC-2119 keyword**; they stand, so
`openspec validate` gates on ERROR. A new delta that trips the warning is a defect.

### A requirement's heading is `### Requirement: `

`openspec` parses a requirement only from a `### Requirement: ` heading. A
heading written as ``### `billing/FR-012` — the rule`` is prose to the parser:
not validated, not counted, and archive silently drops a MODIFIED delta
naming it. Repairing such a heading is not an amendment; changing what a
requirement says is, and goes through archiving.

## Change metadata

```yaml
# openspec/changes/<id>/.openspec.yaml
schema: lagrange
id: add-custom-domains
status: draft | approved | in-progress | verified | archived
priority: 2
capabilities: [deploy, billing]
depends_on: [add-build-pipeline]
blast_radius: contained | coupled | critical
autonomy: unattended | attended | human-authored
level: platform | product | structure | process   # a draft must declare it
stream: deploy             # a group of related work; `openspec: [streams:]` lists them
exclusive: true            # a person's override: this change runs alone
milestone: m1              # a name from `openspec: [milestones:]`
plan: ready                # asks the loop to plan the draft again
origin: agent              # set when an agent proposed the change
```

The blast-radius-to-autonomy mapping is in `config.yaml`'s `context:`.
`mix gatehouse.openspec.roadmap` derives waves, states and milestones from
these fields and writes no file. A draft is planned when it holds
`design.md`, `tasks.md` and a contract, or sets `skip_specs: true` and
holds `tasks.md`, and does not read `plan: ready`
(`Gatehouse.OpenSpec.Roadmap.planned?/3`).

A spec lane runs `mix gatehouse.openspec.approve CHANGE --by orchestrator
--check` before it hands a change back and fixes what it names: the dry
run writes nothing, runs for an agent, and exits non-zero on what the
orchestrator's approval would leave to the person.

### Package code is extracted, not invented

Principle XIII: code moves into a package when a second app or product
needs what a first one already runs. A missing package is made, so it is
no reason to copy code or narrow a change. The home is the first that fits:

1. an existing package of the code's layer (`ops/layers.exs`);
2. a new `packages/lagrange_<name>` copied from `packages/lagrange_site`, its
   path listed under its layer in `ops/layers.exs`;
3. a new package in a `library`, `tenant_runtime` or `platform_client`
   role, for code a tenant application installs.

A product's web app is no shared home: web code two apps share goes to a package on `plug`.

- A `level: platform` draft's proposal names two consumers, the first by a
  file that exists, with `Cost:` and `Escape hatch:` lines, or says
  `one (incubating)` and names no `packages/<name>/lib` path. (unenforced)
- `mix gatehouse.surface [--write]`, a `precommit` step (`Gatehouse.PackageSurface`, the kit half `Ops.KitSurface`): no new
  export or option that nothing outside the package uses, no rules held as
  data, and `Application` env read only in the package's Config module,
  against `packages/*/surface.baseline` and `options.ceiling`; a baseline row
  that no longer holds fails. Each public function is classed from the
  compiler's call data (`dead`, `test-only`, `own-package`, `cross-package`,
  `product`, `callback`); a documented `own-package` function the baseline
  does not hold fails: add `@doc false` or `tier: :internal`.
- A module a product may name says so: `@moduledoc tier: :public` or
  `tier: :extension`. A text moduledoc with no tag is internal
  (`platform/FR-088`); `mix gatehouse.tier --surface` lists what is published.
- The `new_exports` source rule fails a public `def` the diff adds with no
  caller in `lib/` outside its module, unless it is `@impl`, `@doc false`,
  `tier: :internal`, a `callbacks:` behaviour's, or named in the package's
  usage rules.

## Naming

- Change ids: kebab-case, verb-led — `add-custom-domains`, not `domains` or `wip`.
- Capability directories are named for what they cover; the declarative ones
  match a domain kebab-cased. Each package's `config/config.exs`
  `ash_domains` is the authoritative list:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Lagrange.Accounts` | Token, User, Membership, Invitation, Event |
  | `engine` | `Lagrange.Engine` | Thread, Run, TenantAdmission, RunEvent, Gate, Stage |
  | `tenancy` | `Lagrange.Tenancy` | Tenant |
  | `metering` | `Lagrange.Metering` | ConsumptionRecord, AccountingGap, OffboardedTenant; `period_totals` is what billing's overage and the settings usage read (`bill-tenants-for-plans-and-tokens`) |
  | `model-access` | `Lagrange.ModelAccess` | Credential, plus domain-module escape hatches |
  | `assets` | `Lagrange.Assets` | Asset, Tag, AssetTag (`store-project-assets` 3.1) |
  | `billing` | `Lagrange.Billing` | Plan, Subscription, SubscriptionCharge, CreditPack; ProviderEvent, UsageReport: history; paid via `LagrangePayments` (`own-subscriptions-through-payments`) |
  | `operators` | `Lagrange.Operators` | Operator, Token, AuditEvent: the platform's own staff, not customers (`stand-up-the-admin-app`) |
  | `hosting` | `Lagrange.Hosting` | Project, Environment, SandboxRecord, Deployment and the application records: the sandbox, build and publish lifecycle (`adopt-the-hosting-requirements`) |
  | `hosting-routing` | `Lagrange.Hosting.Routing` | DomainRegistration, ProjectLabel, CrawlerFile, AuthorizationRecord: labels, the certificate gate and the proxy route set |

  Domain-less capabilities are prose-primary, graded by their scenarios
  alone (`mix gatehouse.openspec.ash_sync` sees only `ash_domains`): `deployment`,
  `admin-console` (`packages/lagrange_admin_kit`), `web-shell` and `agents`
  (`Lagrange.Deliverables`).

  Read a requirement with `mix gatehouse.openspec.show <id|capability>`.
  There is no `preview`, `storage` or `adapters` capability.
- Requirement and scenario IDs are namespaced and **permanent**: `008-FR-013a`
  keeps its prefix wherever it lands. See [`domain.md`](domain.md).
- Two ID namespaces exist, and picking the wrong one falsifies the record:
  - `NNN-FR-xxx` — a Spec Kit spec stated it; the OpenSpec spec carries it
    forward unchanged.
  - `<capability>/FR-xxx` — no Spec Kit predecessor; first stated in the
    capability spec (the form `{#capability/requirement/S2}` uses).

  A `NNN-` number belongs only to a requirement that spec made.
- Scenario ids are addressable: `{#capability/requirement/S2}`, and tests tag
  `@tag criterion: "..."` so coverage is computable.
- Migrations: `mix ash.codegen <snake_case_name>`.
- A platform migration never removes what the serving release reads
  (`deployment/FR-072`): the old release serves on the new schema. A column's removal takes two
  deploys: stop using it (`migration_ignore_attributes`), then drop it in a
  migration marked `@contraction true`. A guarded contraction names `@moves
  [Module]` (`report/0`); setup runs it first. A rename is add, backfill, switch
  reads, contract; a type change is a contraction. An index on an existing
  table is `concurrently: true` with `@disable_ddl_transaction true` and
  `@disable_migration_lock true`. (unenforced)
- One package tree, `packages/`; a package's role is the `ops/layers.exs`
  layer that names its directory (`platform/FR-011`):
  - `framework` and `platform` packages are Lagrange's own, layered as ADR
    0008. A `library` package takes its own root (`LagrangeMedia`); the rest
    live under `Lagrange.*`. Products live in their own repositories.
  - `library`, `tenant_runtime` and `platform_client` packages are what a
    tenant application installs. Generated code names only `LagrangeApp`
    modules (`platform/FR-014`), and an application depends on them by
    `LagrangeGen.dependencies/0`. Their names are written into tenant source:
    treat them as public API and change them only additively.
  - An installable package depends on no framework or platform package and
    no product, and names no `Lagrange.*` module. It meets the platform over
    HTTP only.

## Elixir conventions

- Domain behavior through code interfaces, never hand-built queries at call sites.
  (check: source_rules)
- The database filters, sorts, counts and limits, never Elixir. `Ash.read!` or a
  `list_*` interface piped into `Enum.filter`/`sort_by`/`count`/`take` on the rows'
  fields is the anti-pattern Ash's
  [Working with LLMs](https://hexdocs.pm/ash/working-with-llms.html) guide names. Use
  a read action's filter, a preparation, an aggregate, a calculation or `exists/2`
  instead. Load relationships with `load:`, never `Ash.get` in a loop.
  (check: source_rules)
- No raw `Repo`/`Ecto.Query` against a table an Ash resource owns. It bypasses
  policies and tenancy and decays silently when the resource changes.
  `Oban.Job` is fine. A counted bulk delete compiles its `WHERE` from a read
  action with `Ash.Query.data_layer_query/1`.
- Authorization is Ash policies only; no layer reimplements a decision.
- Reusable changes, validations, preparations and checks live in named modules.
- Every public action carries a `description` — it is introspectable, so it is how
  the DSL carries its own prose. Write it on the action, not as prose in the
  spec (Principle III). Never hand-edit an `<!-- ash-derived:start -->`
  region: change the resource and re-sync. (check: described_actions)
- Consult usage rules before using a dependency's API. Never assume framework
  behavior from memory. (unenforced)
- Touching a resource, action, policy, calculation, aggregate or migration:
  load the `ash-framework` skill first. Touching LiveView, HEEx, components,
  controllers or forms: load `phoenix-framework`. They hold the upstream usage
  rules, kept out of `CLAUDE.md`.
- HTTP goes through `Req`. Never add `:httpoison`, `:tesla` or `:httpc`.
  (check: source_rules)
- A side effect of a write (mail, a provider call, a storage delete, a job
  for another system) is declared in the resource's `effects` section, never
  called from a change, a validation or an `after_transaction` hook through
  `after_commit`. The outbox records it in the write's transaction and runs
  it after the commit, with retries and one idempotency key per run. A
  generic action records it with `Lagrange.Resource.Effects.enqueue/4`. Tests
  call `Lagrange.Resource.Effects.Testing.run_effects/0` to make it happen.
  `mix effects.check` fails on a new call site (`platform/FR-023`). (unenforced)
- A context is reached from outside only through its exports
  (`platform/FR-003`). `ops/contexts.exs` lists, per context, its layer and
  the modules other contexts and the web apps may name. A new reference
  into another context names one of its exports, or adds the module to that
  context's `exports` in the same diff. An export covers its own module, not
  the modules nested in it. Ash domains in `ash_domains` and their resources
  are exported without being listed (`platform/FR-030`). A product checks its own
  contexts with `mix gatehouse.graph --check`, and names a package module
  only when the package's `api.snapshot` lists it. (check: layers)
- An Ash relationship or a foreign key never points to a higher layer
  (`platform/FR-032`, `platform/FR-033`). (unenforced)
- Comments: the moduledoc states the job, the contract and the requirement
  id; history is in git. No restating the code, the spec or tasks.md, no
  decision records, no narration; a comment earns its place only for a
  present trap the code cannot show. Budget: a moduledoc of 40 lines in `lib` and 25 in `test`, a comment block of 12
  lines, and one `⚠️` of at most 3 lines per block, before a present trap
  only. A block that must stay long (a state table) carries
  `lint.comments:long`. (unenforced)

## Web layer

- A live view follows a run or a resource through `LagrangeWeb.Shell.Live.RunFeed`
  (`follow/2`, `follow_topic/3`) and reads `@feed` with no read per event;
  nothing under `live/` subscribes itself. (unenforced)

Components in an admin app built on `lagrange_admin_kit`:

- An admin page is built from `<.page_header>`, `<.card>`, `<.table>`,
  `<.status_badge>` and `<.modal>` in `LagrangeAdminWeb.CoreComponents`. A
  state's colour comes from `Format.tone/1` through `<.status_badge>` or
  `tone_text/2`, and every money, duration, percent, time or empty value is
  formatted by `LagrangeAdminWeb.Format`. A page adds no formatter or tone map
  of its own; a missing case goes into `Format`.
- A page that changes agent configuration mounts `LagrangeAdminWeb.AgentWriter`
  rather than guarding its own events.
## Gates

The tiers and why each gate step sits where it does: [`gates.md`](gates.md).

A `*.ceiling` or `ops/baselines/*.tsv` row is a measured number. A gate
prints each overflow as a finding and exits 0 (`testing/FR-059`). When a
number falls, lower the row with the `--write` task its hint in
`.gatehouse.exs` names; a raise needs no trailer.

## Testing

Moved to [`testing-evidence.md`](testing-evidence.md).

