# Axonn — project conventions

The detail behind the rules `openspec/config.yaml` injects: stack, layout, naming,
Elixir and web conventions. `openspec/principles.md` states what binds.
`config.yaml`'s `context:` and `rules:` reach every artifact prompt and this file does
not: rely on `config.yaml` for what you cannot afford to miss.

Axonn is a multi-tenant platform where agents generate designs and turn them
into working full-stack applications, running untrusted generated code for
many tenants. Further stacks arrive behind adapters (Principle VI).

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

Pin exact versions in `mix.lock` and re-verify compatibility before bumping
anything the project has flagged as fragile.

Service versions (Postgres, pgvector, pgbouncer, Caddy, mise, Garage and every
compose or Dockerfile image) are pinned once, in `services.env`; Ansible,
compose, the Dockerfiles and the test kit read it. Bump with the operator's
cadence: a security fix within 7 days, other patches monthly in one batch.
The weekly `services-outdated` GitLab schedule (`SERVICES_OUTDATED=1`) runs
`mix services.outdated`; red means a pin is behind and the job prints the
lines to paste. Paste them, run `mix test` on `service_pin_test.exs`, and
provision once so the read-backs confirm the host.

## Where things live

```
openspec/
  config.yaml              # the injected seam: context + per-artifact rules
  principles.md            # thirteen principles; read-only to an implementing agent
  specs/<capability>/      # SOURCE OF TRUTH — current behavior
  changes/<change-id>/     # proposals in flight
    proposal.md            #   why, scope, non-goals, assumptions
    contract.yaml          #   machine-checkable resource delta  ← agent CANNOT write
    specs/<cap>/spec.md    #   prose delta — residue only
    design.md              #   approach + Principle XI reuse record
    tasks.md               #   generated from contract.yaml
    scr/                   #   Spec Change Requests
  changes/archive/         # completed; the record of what shipped
  schemas/                 # artifact chains: axonn, axonn-minimal
  adr/                     # decisions that outlive their change
  questions/               # open clarifications
  templates/               # scr.md, question.md
docs/agents/conventions.md # this file
```

## Writing a change

1. `openspec-explore`: free conversation, no artifacts, whenever anything is
   unclear.
2. `openspec-propose`: creates the change folder.
3. Author `contract.yaml` first, then prose deltas for the residue only.
4. `design.md` carries the Principle XI reuse record for any general
   capability; zero candidates named is a failing record.

The clarification budget and the Non-Goals rule are in `config.yaml`'s
`rules.proposal`, which binds even an agent that skips this file.

### Write the SHALL in the body, not only in the header

`openspec validate --strict` warns when a requirement's RFC-2119 keyword
appears only in its `### Requirement:` header. Put a `SHALL` or `MUST`
sentence in the body too. (check: openspec validate)

⚠️ **Eleven archived requirements carry no RFC-2119 keyword** (seven in the `agents-*`
siblings, four in `model-access`); they stand, so `openspec validate` gates on ERROR.
A new delta that trips the warning is a defect.

### A requirement's heading is `### Requirement: `

`openspec` parses a requirement only from a `### Requirement: ` heading. A
heading written as ``### `studio/FR-012` — the rule`` is prose to the parser:
not validated, not counted, and archive silently drops a MODIFIED delta
naming it. Repairing such a heading is not an amendment; changing what a
requirement says is, and goes through archiving.

## Change metadata

```yaml
# openspec/changes/<id>/.openspec.yaml
schema: axonn
id: add-custom-domains
status: draft | approved | in-progress | verified | archived
priority: 2
capabilities: [deploy, billing]
depends_on: [add-build-pipeline]
blast_radius: contained | coupled | critical
autonomy: unattended | attended | human-authored
level: platform | product | structure | process   # a draft must declare it
```

The blast-radius-to-autonomy mapping is in `config.yaml`'s `context:` and is
enforced by `pawl run`, not by this file.

### Package code is extracted, not invented

Principle XIII: code moves into a package when a second app or product
needs what a first one already runs. A missing package is made, so it is
no reason to copy code or narrow a change. The home is the first that fits:

1. an existing package of the code's layer (`ops/layers.exs`);
2. a new `packages/axonn_<name>` copied from `packages/axonn_media`, its
   path listed under its layer in `ops/layers.exs`;
3. a new package in a `library`, `tenant_runtime` or `platform_client`
   role, for code a tenant application installs.

`apps/axonn_web` is no shared home (`axonn_admin` takes it in tests only):
web code two apps share goes to a package on `plug`.

Two checks hold it:

- `mix openspec.check` (`Axonn.OpenspecCheck.Consumers`): a
  `level: platform` draft's proposal names two consumers, the first by a
  file that exists, with `Cost:` and `Escape hatch:` lines, or says
  `one (incubating)` and names no `packages/<name>/lib` path.
- `mix package_surface`, a `precommit` step (`Gatehouse.PackageSurface`, the kit half `Ops.KitSurface`): no new
  export or option that nothing outside the package uses, no rules held as
  data, and `Application` env read only in the package's Config module,
  against `packages/*/surface.baseline` and `options.ceiling`.

## Naming

- Change ids: kebab-case, verb-led — `add-custom-domains`, not `domains` or `wip`.
- Capability directories are named for what they cover. Eleven are declarative and
  match a domain kebab-cased; the rest own no resource. For the declarative eleven,
  `config/config.exs`'s `ash_domains` is the authoritative list:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Axonn.Accounts` | Token, User, Membership, Invitation, Event |
  | `agents` | `Axonn.Engine` | Thread, Run, TenantAdmission, RunEvent, Gate, Stage |
  | `sandbox` | `Axonn.Hosting` | includes `Project` — there is no `projects` capability |
  | `tenancy` | `Axonn.Tenancy` | Tenant |
  | `metering` | `Axonn.Metering` | ConsumptionRecord, AccountingGap, OffboardedTenant; `period_totals` is what billing's overage and the settings usage read (`bill-tenants-for-plans-and-tokens`) |
  | `routing` | `Axonn.Routing` | DomainRegistration, AuthorizationRecord |
  | `model-access` | `Axonn.ModelAccess` | Credential, plus domain-module escape hatches |
  | `design` | `Axonn.Design` | Variant |
  | `assets` | `Axonn.Assets` | Asset, Tag, AssetTag (`store-project-assets` 3.1) |
  | `billing` | `Axonn.Billing` | Plan, Subscription, SubscriptionCharge, CreditPack; ProviderEvent, UsageReport: history; paid via `AxonnPayments` (`own-subscriptions-through-payments`) |
  | `operators` | `Axonn.Operators` | Operator, Token, AuditEvent: the platform's own staff, not customers (`stand-up-the-admin-app`) |

  Domain-less capabilities are prose-primary, graded by their scenarios
  alone (`mix openspec.ash.sync` sees only `ash_domains`). The studio
  surface is seven: `studio-shell`, `studio-transcript`, `studio-composer`,
  `studio-canvas`, `studio-editing`, `studio-application` and
  `studio-settings`, sharing the `studio/FR-NNN` namespace (`mix
  openspec.id.next studio` mints the next id). `deployment` and
  `admin-console` (`apps/axonn_admin`) are domain-less too.

  Read a requirement with `mix gatehouse.openspec.show <id|capability>`.

  `design`, `agents` and `sandbox` have siblings sharing the parent's namespace:
  `design-gallery`, `design-pages`, `design-materialization`,
  `design-research`, `design-catalog`, `design-lanes`, `design-capture`,
  `agents-briefing`, `agents-transcript`, `agents-roles`, `agents-runs`,
  `agents-flows`, `agents-records`, and `sandbox-deployments`.
  The parent keeps its Purpose, Non-Goals, its `contract.md` and the
  requirements about the domain's resources; a new requirement goes to the
  sibling whose code owns its behaviour.

  `design-catalog`: the database is the template catalog; the seed only adds a missing
  slug and reports a changed shipped document as drift. A template is one or more
  pages, its digest derived from them. `design-gallery`: every page is previewed from
  the gallery origin only, not inline on Studio's or the admin's. An item listing only
  reads items: `Axonn.Design.Items` answers what a run may be given.

  There is no `preview`, `storage`, `adapters`, `observability` or
  `verification` capability; seeding one takes a change.
- Requirement and scenario IDs are namespaced and **permanent**: `008-FR-013a`
  keeps its prefix wherever it lands. See [`domain.md`](domain.md).
- Two ID namespaces exist, and picking the wrong one falsifies the record:
  - `NNN-FR-xxx` — a Spec Kit spec stated it; the OpenSpec spec carries it
    forward unchanged.
  - `<capability>/FR-xxx` — no Spec Kit predecessor. Found while building, first
    stated in the capability spec. Matches the scenario addressing form already
    in use (`{#capability/requirement/S2}`).

  A `NNN-` number belongs only to a requirement that spec made.
- Scenario ids are addressable: `{#capability/requirement/S2}`, and tests tag
  `@tag criterion: "..."` so coverage is computable and repeat failures are
  fingerprintable.
- Migrations: `mix ash.codegen <descriptive_lower_snake_case>`.
- A platform migration expands; it never removes what the serving release
  still reads (`deployment/FR-072`). During a deploy the old release serves
  on the new schema. A column's removal ships in two deploys: the first
  stops reading and writing it (drop it from the resource with
  `migration_ignore_attributes`, or keep the attribute unused), the second
  adds the migration that removes it, with `@contraction true` in the
  module. A rename is add, backfill, switch reads, then that contraction. A
  type change is a contraction too. An index on an existing table is created
  `concurrently: true`, with `@disable_ddl_transaction true` and
  `@disable_migration_lock true`. (check: migrations.check)
- One package tree, `packages/`; a package's role is the `ops/layers.exs`
  layer that names its directory (`platform/FR-011`):
  - `framework` and `platform` packages are Axonn's own, layered as ADR 0008.
    A `library` package takes its own root (`AxonnMedia`); the rest live
    under `Axonn.*`. Products stay in `apps/`.
  - `library`, `tenant_runtime` and `platform_client` packages are what a
    tenant application installs. Generated code names only `AxonnApp`
    modules (`platform/FR-014`), and an application depends on them by
    `AxonnGen.dependencies/0`. Their names are written into tenant source:
    treat them as public API and change them only additively.
  - An installable package depends on no framework or platform package and
    no app, and names no `Axonn.*` module. It meets the platform over HTTP
    only.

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
  policies and tenancy, and it decays silently when the resource changes.
  `Oban.Job` is fine. A counted bulk delete compiles its `WHERE` from a read
  action with `Ash.Query.data_layer_query/1`. The `ash-framework` skill's
  preamble has the details.
- Authorization is Ash policies only. No layer reimplements an authorization
  decision.
- Reusable changes, validations, preparations, checks live in named modules.
- Every public action carries a `description` — it is introspectable, so it is how
  the DSL carries its own prose. `mix openspec.ash.sync` lists the public
  actions missing one (inside a pawl run the runner does it for you). Write
  it on the action, not as prose in the spec (Principle III). Never hand-edit
  an `<!-- ash-derived:start -->` region: change the resource and re-sync. (check: openspec.ash.sync)
- Consult usage rules before using a dependency's API. Never assume framework
  behavior from memory — `mix usage_rules.search_docs` exists for this. (unenforced)
- Touching a resource, action, policy, calculation, aggregate or migration:
  load the `ash-framework` skill first. Touching LiveView, HEEx, components,
  controllers or forms: load `phoenix-framework`. They hold the upstream usage
  rules, kept out of `CLAUDE.md` because they cost ~16k tokens in every session.
- HTTP goes through `Req`. Never add `:httpoison`, `:tesla` or `:httpc`.
  (check: source_rules)
- A side effect of a write (mail, a provider call, a storage delete, a job
  for another system) is declared in the resource's `effects` section, never
  called from a change, a validation or an `after_transaction` hook through
  `after_commit`. The outbox records it in the write's transaction and runs
  it after the commit, with retries and one idempotency key per run. A
  generic action records it with `Axonn.Resource.Effects.enqueue/4`. Tests
  call `Axonn.Resource.Effects.Testing.run_effects/0` to make it happen.
  `mix effects.check` fails on a new call site (`platform/FR-023`). (check: effects.check)
- A context is reached from outside only through its exports
  (`platform/FR-003`). `ops/contexts.exs` lists, per directory under
  `apps/axonn/lib/axonn` and for the top-level `Axonn` modules, the modules
  other contexts, `axonn_web` and `axonn_admin` may name. A new reference
  into another context names one of its exports, or adds the module to that
  context's `exports` in the same diff. An export covers its own module, not
  the modules nested in it. Ash domains in `ash_domains` and their resources
  are exported without being listed (`platform/FR-030`); listing one, or
  listing a module nothing outside names, fails. Each context's listed count
  equals its ceiling in `ops/baselines/context_exports.tsv`; lower it when
  the list shrinks (`platform/FR-031`).
  `mix ops.context_exports` prints all of these. (check: context_exports)
- An Ash relationship or a foreign key never points to a higher layer
  (`platform/FR-032`, `platform/FR-033`). (check: reference_layers)

## Web layer

The studio surface in `apps/axonn_web` is layered, and dependencies point down
only. The reasons are in
[ADR 0005](../../openspec/adr/0005-the-studio-web-surface-is-layered.md) and
[ADR 0006](../../openspec/adr/0006-a-self-contained-pane-is-a-component.md).

| Layer | Where | Owns | Must not |
|---|---|---|---|
| L4 shell | `live/studio_live.ex` | mount, params, routing through `AxonnWeb.Live.Studio.Routes`, root render | re-implement a pane |
| L3 pane | `live/studio/<feature>.ex`: a LiveComponent when no sibling reads its assigns, else a parent module | its assigns, its domain calls; the parent keeps every subscription | reach into another pane's assigns |
| L2b presenter | beside its slice or component | pure domain-to-view mapping | hold a socket or a process |
| L2 component | `components/studio/**` | typed `attr`/`slot` in, HEEx out | take a socket, `assign`, call `Axonn.*` at runtime, reference `AxonnWeb.Live.*` |
| L1 kit | `shell/ui/*`, `core_components.ex` | styling primitives | know the studio |

- A pane whose assigns no sibling reads is a LiveComponent in `live/studio/`;
  the parent forwards its messages with `send_update/3`. A pane that shares
  the run or the canvas stays a parent module. Under `components/studio/` the
  only LiveComponent is `TranscriptRow`'s measured diff isolation.
- A live view follows a run or a resource through `AxonnWeb.Shell.Live.RunFeed`
  (`follow/2`, `follow_topic/3`) and reads `@feed` with no read per event
  (`studio/FR-400`); nothing under `live/` subscribes itself.
  (check: apps/axonn_web/test/axonn_web/feed_rule_test.exs)
- A colocated hook over 60 lines keeps its `<script :type={Phoenix.LiveView.ColocatedHook}>`
  block in the component, but its body is two lines,
  `import hook from "@/js/studio/<component>/<hook>.js"; export default hook`
  (`@` is the esbuild alias for `assets/`). Pure helpers go in a sibling module
  with a `*.test.js` beside it, run by `npm test` in `assets/`.
- Comments: the moduledoc states the job, the contract and the requirement
  id; history is in git. No restating the code, the spec or tasks.md, no
  decision records, no narration; a comment earns its place only for a
  present trap the code cannot show. Budget: a
  moduledoc of 40 lines in `lib` and 25 in `test`, a comment block of 12
  lines, and one `⚠️` of at most 3 lines per block, before a present trap
  only. `mix lint.comments` enforces it; `apps/*/prose.ceiling` only goes
  down. A block that must stay long (a state table) carries
  `lint.comments:long`. (check: lint.comments)

Styling and assets:

- `assets/css/tokens/theme.css` is the one hand-authored token source. Every
  colour is written there once per appearance: light on `:root`, dark in
  its `@variant dark` block (the choice, or the system when there is none). Components use the role classes that
  `app.css` maps onto it: no raw colours, no daisyUI classes, no `@apply`.
  `mix design.lint` enforces this in `precommit`, and the FR-262/S4 browser
  check holds every text role to 4.5:1 on every ground.
- Buttons take a `variant`: `default`, `secondary`, `special`, `destructive`,
  `positive`, `attention`, `outline`, `inverse`, `ghost` or `link`. The face
  is `ax-control` and its layers; a call site never composes its own
  (`design.lint` `bespoke_button_layer`). (check: design.lint)
- A selectable list row is `ax-row`, selected through `aria-current` or
  `aria-selected`. A floating surface or role border is drawn with
  `ax-hairline`.
- Tailwind v4 has no `tailwind.config.js`; keep the `@import`/`@source` lines at
  the top of `assets/css/app.css`.
- Only the `app.js` and `app.css` bundles exist. Import vendor code into them.
  Page JavaScript is a colocated hook
  (`<script :type={Phoenix.LiveView.ColocatedHook}>`), never a plain inline
  `<script>`. (check: source_rules)
- Use `<.icon name="lucide-...">` and `<.input>` from `core_components.ex`.
  `icon/1` refuses a name outside the pinned Lucide set, takes its colour from
  its container, and is `aria-hidden`.
  `icon_glyphs_test.exs` checks every `lucide-<name>` in `lib` and
  `assets/js` against the pinned set.
  Passing `class` to `<.input>` replaces its default classes, so style it
  fully.
- `flash_group/1` lives in `AxonnWeb.Layouts`. Studio renders its own shell and
  does not use `Layouts.app/1`.

Gates:

- `boundary` compiler: components call no `Axonn.*` at runtime and reference no
  `AxonnWeb.Live.Studio`.
- `design.lint` `component_has_no_socket`: components take no socket.
- `design.lint` `component_declares_attrs`: components read only declared
  assigns.
- `design.lint` `live_component`: no LiveComponent under `components/studio`
  but the allowlisted `transcript_row.ex`; `live/studio/` is not scanned.
- `apps/axonn_web/studio-surface.ceiling`: per-file lines, comment lines and
  counted hits never grow without an edit to the row. A new file needs a row. (check: design.lint)
- `AxonnWeb.Live.Studio.Routes`: two panes claiming one event is a duplicate
  key in a map literal, a warning that `--warnings-as-errors` fails.

Browser errors and the frame origin:

- The frame origin (`AxonnWeb.FrameEndpoint`) stays write-free: no session, no
  parsers, no route that accepts a report (`studio/FR-152`). A preview's errors leave
  by `postMessage` to the Studio page that frames it, and Studio sends them over its
  own LiveView socket as `client_error` (`AxonnWeb.Shell.Live.ErrorPane`). Never add
  an intake route to the frame origin: agent-authored script runs there.
  (check: apps/axonn_web/test/axonn_web/controllers/frame_controller_test.exs:21)
- The reporters: `assets/js/inspector/frame.js` in a design's frame (`fault`,
  `console_error`); `priv/scaffold/inspector.js` in a materialized
  application, inlined only behind the dev-only `:studio_inspector` flag, so
  nothing published runs it; `assets/js/studio/error_reporter.js` for Studio
  itself, which `app.js` wraps every hook in. None changes the page it
  watches, and none is written into a design's document.
- The server decides whose an error is: the tenant from the socket, the
  variant and run from the canvas item it placed. A report's own ids are
  ignored, and an item the socket did not place is dropped.


Components in the admin app (`apps/axonn_admin`):

- An admin page is built from `<.page_header>`, `<.card>`, `<.table>`,
  `<.status_badge>` and `<.modal>` in `AxonnAdminWeb.CoreComponents`. A
  state's colour comes from `Format.tone/1` through `<.status_badge>` or
  `tone_text/2`, and every money, duration, percent, time or empty value is
  formatted by `AxonnAdminWeb.Format`. A page adds no formatter or tone map
  of its own; a missing case goes into `Format`.
- A page that changes agent configuration mounts `AxonnAdminWeb.AgentWriter`
  rather than guarding its own events.
## Gates

The tiers and why each gate step sits where it does: [`gates.md`](gates.md).
The steps themselves are the aliases in `mix.exs`.

### Ceilings

A `*.ceiling` or `ops/baselines/*.tsv` row is a measured number. A gate
prints each overflow as a finding and exits 0; a reviewer reads the findings
and decides (`testing/FR-059`). A row a measure falls under is lowered by
its `--write` task, and a raise needs no trailer.

- A studio file under every cap in the header of
  `apps/axonn_web/studio-surface.ceiling` needs no row.
- When a number falls, lower the row: `mix design.lint --write` for the
  studio ceiling, `mix ops.domain_graph
  --write-baseline` for the domain graph.

## Testing

Moved to [`testing-evidence.md`](testing-evidence.md): Principle IX,
properties over examples, fault injection and its record grammar, the
no-behavior marker, browser journeys, flake.

