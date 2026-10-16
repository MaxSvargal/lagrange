# Axonn — project conventions

The detail behind the rules `openspec/config.yaml` injects: stack, layout, naming,
Elixir conventions and the gate tiers.
`openspec/principles.md` states what must be complied with; this file elaborates
how. `openspec/config.yaml`'s `context:` and `rules:` carry the subset an agent
must have without going looking, and that subset is delivered into every artifact
prompt — nothing here is. Read this when you need the detail; rely on
`config.yaml` for the rules you cannot afford to miss. (unenforced)

## What this is

A multi-tenant platform where agents generate designs and turn them into working
full-stack applications. It runs untrusted, machine-generated code on behalf of
many tenants. v1 targets Elixir; additional stacks arrive behind adapters
(Principle VI), Next.js first.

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

## Where things live

```
openspec/
  config.yaml              # the injected seam: context + per-artifact rules
  principles.md            # twelve principles; read-only to an implementing agent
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
docs/legacy/specify/       # pre-2.0.0 spec corpus, READ ONLY
docs/legacy/               # finished migration runbooks and version history
```

## Writing a change

1. `openspec-explore` — free conversation, no artifacts. Do this when anything is
   unclear; it is the cheapest place ambiguity ever gets resolved.
2. `openspec-propose` — creates the change folder.
3. Author `contract.yaml` first, then prose deltas for the residue only.
4. `design.md` carries the Principle XI reuse record for any general capability.
   Zero candidates named is a failing record, not an empty section.

The clarification budget and the Non-Goals rule are in `config.yaml`'s
`rules.proposal`, because an agent that never opens this file still has to obey
them. (unenforced)

### Write the SHALL in the body, not only in the header

`openspec validate --strict` warns when a requirement's RFC-2119 keyword appears
only in its `### Requirement:` header. Put a `SHALL` or `MUST` sentence in the
body too. The header names the rule; the body is what a reader is held to, and a
body that only narrates leaves the obligation in a title nobody quotes. (check: openspec validate)

⚠️ **Eleven requirements carry no RFC-2119 keyword at all — seven in
`agents` (six now in `openspec/specs/agents-runs/spec.md`, one in
`openspec/specs/agents-transcript/spec.md`), four in `openspec/specs/model-access/spec.md` —
and they are not being fixed.** A capability spec is amended only by archiving a
change, never by direct edit, so those eleven stand until a change amends the
requirements themselves. (The model-access four were invisible until 2026-09-11,
when the heading repair below made the parser see them.) They are WARNING-level,
not ERROR,
and a repo-wide `openspec validate` gate is therefore scoped to **ERROR** — it
would otherwise demand an edit the project forbids. This applies to the
already-archived corpus only: a *new* delta that trips the warning is a defect,
and every change in flight as of 2026-09-11 validates clean under `--strict`.
Recorded by `drain-the-unarchived-backlog` task 2.6. (unenforced)

### A requirement's heading is `### Requirement: ` — the prefix is load-bearing

`openspec` parses a requirement only from a `### Requirement: ` heading. A
heading written as ``### `studio/FR-012` — the rule`` is prose to the parser:
it is not validated, not counted, and a MODIFIED delta naming it looks like a
delta against a requirement that does not exist. Archive drops such a block
silently, so the modification is lost with no error anywhere.

Repairing a heading so the parser can see a requirement is **not** an
amendment; changing what a requirement says still is, and still goes through
archiving.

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
```

The blast-radius-to-autonomy mapping is in `config.yaml`'s `context:` and is
enforced by `pawl run`, not by this file.

## Naming

- Change ids: kebab-case, verb-led — `add-custom-domains`, not `domains` or `wip`.
- Capability directories are named for what they cover. Eleven are declarative and
  match a domain kebab-cased; the rest own no resource. For the declarative eleven,
  `config/config.exs`'s `ash_domains` is the authoritative list — do not invent
  one: (unenforced)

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
  | `billing` | `Axonn.Billing` | Plan, BillingAccount, Subscription, ProviderEvent, UsageReport: the provider's mirror; money moves only at the provider (`bill-tenants-for-plans-and-tokens`) |
  | `operators` | `Axonn.Operators` | Operator, Token, AuditEvent: the platform's own staff, not customers (`stand-up-the-admin-app`) |

  The studio surface has no domain. `Axonn.Studio` is deliberately not
  one — it is the composition module `axonn_web` calls and owns no resource — but
  the surface a person looks at still makes promises, so it is seeded as seven
  sibling capabilities that hold them: `studio-shell`, `studio-transcript`,
  `studio-composer`, `studio-canvas`, `studio-editing`, `studio-application`
  and `studio-settings` (split by `split-the-studio-spec`, OPEN-031). They share
  the `studio/FR-NNN` namespace: the prefix names the namespace, not the
  directory; `mix openspec.id.next studio` mints the next one. Per Principle VIII that guarantee is the weaker one, carried by
  tests rather than by the DSL. It is also unreachable by the derived-region
  gate: `mix openspec.ash.sync` iterates `ash_domains` and derives each capability
  name from a domain, so a domain-less capability is invisible to it. A prose-primary capability is graded by its scenarios alone.

  `design` and `agents` have siblings too, split by
  `split-the-design-and-agents-specs`: `design-gallery`, `design-pages`,
  `design-materialization`, `design-research`, `design-catalog`,
  `design-lanes`, and `agents-briefing`, `agents-transcript`, `agents-roles`,
  `agents-runs`. They share the parent's namespace (`design/FR-NNN`,
  `agents/FR-NNN`). `design-capture` (`capture-a-site-as-a-template`) is one
  more `design` sibling: an operator's capture of a live site as a draft
  template, `TemplateCapture` and `CapturePage`, in `design/FR-263` to
  `design/FR-270`. The parent keeps its Purpose, Non-Goals, the derived
  region and the requirements about the domain's resources, because
  `mix openspec.ash.sync` writes only `specs/<domain>/spec.md`; a new
  requirement goes to the sibling whose code owns its behaviour.

  Two of them changed owner with `curate-the-template-catalog`.
  `design-catalog` now says the database is the template catalog: the seed
  only adds a missing slug and reports a changed shipped document as drift,
  and operators curate, list, unlist and retire from the admin. A template is
  one or more pages, and its digest is derived from them. `design-gallery`
  says every page of a template is previewed from the gallery origin only,
  never inline on Studio's or the admin's, because a captured page runs its
  scripts. An item listing overlays the compiled item catalog and never edits
  an item: `Axonn.Design.Items` answers what a run may be given. (unenforced)

  `deployment` is domain-less too: what a production install is
  and the steps it runs from the release. It is prose-primary for the same reason.

  `admin-console` is domain-less too: the admin app (`apps/axonn_admin`), its
  origin, its session and the rules every admin screen follows. It owns no
  resource; its screens act on other domains' resources as an operator, so
  its scenarios are graded by tests, not by a derived region.

  There is no `preview`, `storage`, `adapters`,
  `observability` or `verification` capability. Those are prose-primary or do not
  exist yet; seeding one is a change, not a directory. (unenforced)
- Requirement and scenario IDs are namespaced and **permanent**: `008-FR-013a`
  keeps its prefix wherever it lands. Never renumber. (unenforced)
- Two ID namespaces exist, and picking the wrong one falsifies the record:
  - `NNN-FR-xxx` — a Spec Kit spec stated it; the OpenSpec spec carries it
    forward unchanged.
  - `<capability>/FR-xxx` — no Spec Kit predecessor. Found while building, first
    stated in the capability spec. Matches the scenario addressing form already
    in use (`{#capability/requirement/S2}`).

  Attaching a `NNN-` number to a requirement that spec never made credits it with
  a decision it did not take. Seeding `model-access` produced seven of these:
  buffer integrity, the telemetry seam, and row placement are all things `015`
  never said. (unenforced)

  `openspec/CROSSOVER.md` reads this distinction the other way round: a capability
  spec carrying `NNN-FR-xxx` has taken that Spec Kit bundle's requirement over,
  and one carrying only `<capability>/FR-xxx` has taken nothing over.
- Scenario ids are addressable: `{#capability/requirement/S2}`, and tests tag
  `@tag criterion: "..."` so coverage is computable and repeat failures are
  fingerprintable.
- Migrations: `mix ash.codegen <descriptive_lower_snake_case>`.
- Two package trees, split by who installs them
  (`give-tenant-apps-their-own-package-tree`):
  - `packages/` is Axonn's own, layered as ADR 0008: `axonn_resource`
    (`Axonn.Resource.*`, `Axonn.Scope`) and `axonn_platform` (L1),
    `axonn_engine` (L2, the framework: pipeline DSL, behaviours a product
    implements, runtime). Modules live under `Axonn.*`. Products stay in
    `apps/` (L3).
  - `sdk/` is what a tenant application installs: `axonn_kit` (`AxonnKit`,
    the generator; Build calls it too), `axonn_ai` (`AxonnAi`, the client
    of the platform's AI gateway), `axonn_payments` (`AxonnPayments`).
    Each takes its own root because its names are written into tenant
    source; treat them as public API and change them only additively.
  - Axonn may depend on `sdk/`; an `sdk/` package depends on no Axonn
    package and names no `Axonn.*` module. It meets the platform over
    HTTP only.

## Elixir conventions

- Domain behavior through code interfaces, never hand-built queries at call sites. (unenforced)
- The database filters, sorts, counts and limits, never Elixir. `Ash.read!` or
  a `list_*` interface piped into `Enum.filter`/`sort_by`/`count`/`take` on the
  rows' fields is the anti-pattern Ash's
  [Working with LLMs](https://hexdocs.pm/ash/working-with-llms.html) guide
  names. Use a read action's filter, a preparation, an aggregate, a calculation
  or `exists/2` instead. Load relationships with `load:`, never `Ash.get` in a
  loop. (unenforced)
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
- HTTP goes through `Req`. Never add `:httpoison`, `:tesla` or `:httpc`. (unenforced)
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
  `mix run --no-start ops/scripts/context_exports.exs` prints all of these. (check: apps/axonn/test/context_exports_test.exs)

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
- A colocated hook over 60 lines keeps its `<script :type={Phoenix.LiveView.ColocatedHook}>`
  block in the component, but its body is two lines,
  `import hook from "@/js/studio/<component>/<hook>.js"; export default hook`
  (`@` is the esbuild alias for `assets/`). Pure helpers go in a sibling module
  with a `*.test.js` beside it, run by `npm test` in `assets/`.
- Comments: the moduledoc states the job, the contract and the requirement
  id; the id is the link to the rule, and history is in git. Write the
  fewest words that keep the code usable: no restating what the code, the
  spec or tasks.md already say, no decision records, no "we tried X",
  no step-by-step narration of the change. A comment earns its place only
  for a present trap the code cannot show. Delete such prose when you
  touch it. Budget: a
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
  `<script>`. (unenforced)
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

- The frame origin (`AxonnWeb.FrameEndpoint`) stays write-free: no session,
  no parsers, no route that accepts a report (`studio/FR-152`). A preview's
  errors leave by `postMessage` to the Studio page that frames it, and Studio
  sends them over its own LiveView socket as `client_error`
  (`AxonnWeb.Shell.Live.ErrorPane`). Never add an intake route to the frame
  origin: agent-authored script runs there. (unenforced)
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

A `*.ceiling` or `ops/baselines/*.tsv` row is a measured number that may
fall freely and rises only with a reason (`verification/FR-041` to
`FR-043`).

- A studio file under every cap in the header of
  `apps/axonn_web/studio-surface.ceiling` needs no row. Split a file over
  a cap before adding its row.
- When a number falls, lower the row: `mix design.lint --write` for the
  studio ceiling, `mix run --no-start ops/scripts/domain_graph.exs
  --write-baseline` for the domain graph. Neither raises a row.
- When a number must rise, add a commit trailer `Ratchet-Raise: <path>
  <row> -- <reason>` (the path alone covers every row of a regenerated
  file), or annotate the row with `# change: <id>` naming the change that
  raises it. `commit-msg` and `openspec.check` refuse an unexplained raise,
  and the message names the row and the trailer to add. (check: ratchet raises explained)
- `ops/baselines/ratchet_raises.tsv` holds the 30-day raise count per file;
  `openspec.check` fails a file over its row.

## Testing

Moved to [`testing.md`](testing.md), "What makes a test evidence": Principle IX,
properties over examples, fault injection and its record grammar, the
no-behavior marker, browser journeys, flake.

