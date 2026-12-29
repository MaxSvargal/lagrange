# Lagrange project conventions

Stack, layout, naming, Elixir and web conventions behind `openspec/config.yaml`'s
`context:` and `rules:`, the only text every artifact prompt gets.
`openspec/principles.md` states what binds.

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
| Database | PostgreSQL everywhere: cloud and desktop, one engine |
| HTTP client | Req (`req_cassette` for recorded interactions) |
| Property testing | `stream_data` |
| Feature testing | `phoenix_test`, `phoenix_test_playwright` driver |

Pin exact versions in `mix.lock`; re-verify before bumping anything flagged fragile.

Service versions (Postgres, pgvector, pgbouncer, Caddy, mise, Garage, every
compose and Dockerfile image) are pinned once, in `services.env`, which
Ansible, compose, the Dockerfiles and the test kit read. A security fix
ships within 7 days, other patches monthly in one batch. `mix services.outdated`
(`lagrange_host`, Axonn's weekly job) prints the lines to paste when a pin is
behind; then run `service_pin_test.exs` and provision once.

## Where things live

```
openspec/
  config.yaml              # the injected seam: context + per-artifact rules
  principles.md            # product principles; read-only to an implementing agent
  specs/<capability>/      # SOURCE OF TRUTH — current behavior
  changes/<change-id>/     # proposals in flight
    proposal.md            #   why, scope, non-goals, assumptions
    contract.yaml          #   machine-checkable resource delta  ← agent writes it only in a draft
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
appears only in its `### Requirement:` header. The body must say `SHALL` or
`MUST` too. (check: openspec validate)

⚠️ Eleven archived requirements lack the keyword and stand, so `openspec
validate` gates on ERROR; a new delta that trips the warning is a defect.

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
hold: waiting for review   # keeps the loop off the change; a commit removing it lifts it
hold_by: person            # person | orchestrator; absent counts as the person
hold_kind: scope           # scope (deferred by scope) | any other word (a fault, a review)
```

A person's `hold:` of kind `scope` does not hold the changes that depend
on it: they start, the watch keeps one inbox item per dependent ("starts
without X: X deferred by the owner, HOLD"), and only a dependent's tasks
that name X (`{after: X}`, `{needs: X}` or its id in the text) stay held.
A hold with no `hold_kind:` is of kind `scope` when it says "deferred to
v", "not needed for release", "отложено владельцем" or "не нужно для
релиза"; every other hold, and every orchestrator hold, keeps holding
(`verification/FR-10634`, `coding-loop/FR-10464`).

Beside these and `created`, `deferred`, `guards`, `skip_specs`, `version`, `goal`,
`metric` and `migration`, any top-level key is a check finding naming the nearest known key
(`verification/FR-1271`); a product adds its own through `openspec:
[metadata_keys:]`. `mix lagrange.loop hold` and `unhold` write `hold:` and
`hold_by:`; the orchestrator lifts only its own holds. A change a lane
runs takes `mix lagrange.loop claim --branch lane/X CHANGE`, not a
`hold:`; a `hold:` that says "lane X runs it" stops holding once `lane/X`
is on the base.

The blast-radius-to-autonomy mapping is in `config.yaml`'s `context:`.
`mix gatehouse.openspec.roadmap` derives waves, states and milestones from
these fields and writes no file. A draft is planned when it holds
`design.md`, `tasks.md` and a contract, or sets `skip_specs: true` and
holds `tasks.md`, and does not read `plan: ready`
(`Gatehouse.OpenSpec.Roadmap.planned?/3`).

A spec lane runs `mix gatehouse.openspec.approve CHANGE --by orchestrator
--check` before hand-back and fixes what it names: a dry run, for any actor,
non-zero on what the approval would leave to the person.

### Stated rules the gate holds

An agent does not edit `openspec/lessons.tsv`, `openspec/specs/**`, a
change's `contract.yaml`, `openspec/principles.md` or
`packages/gatehouse_openspec/priv/openspec/principles.md`: the `readonly:`
globs of `.gatehouse.exs` name them, an agent's diff is refused and a
person's is reported. An approved contract changes only by
`mix gatehouse.openspec.approve CHANGE --commit`, which an agent runs in a
person's name only on that person's explicit word. (check: readonly)

A ticked task carries a `Fault-injection:` and a `Caught-by:` line under
it, the `tick_requires:` of `.gatehouse.exs`, unless it is marked
`{no-behavior: ...}`. (check: task_ledger)

An open task carries `{tier: gate|mechanical|standard|deep}`; `loop: [tiers:]`
maps it to a coder model and `standard_reviewer` reviews a change with no
deep task (`coding-loop/FR-2157`, the apply-change skill). (check: openspec_check)

A change whose tasks all last ran at `gate` or `mechanical`, not `critical`, is
reviewed on `loop: [models: [light_reviewer:]]` (sonnet at medium; never the
`mechanical` model, `coding-loop/FR-2165`).
(check: packages/lagrange_loop/test/lagrange/loop/tier_route_test.exs)

A task that names no file or no scenario id is thin, a readiness warning
(`verification/FR-9146`); a thin `{tier: deep}` task gets one `brief` turn on
the planner entry before its coder, which appends what it concerns and re-tiers
it `standard` or adds `{briefed: REASON}`, the marker that also keeps a thin
task `deep` unbriefed; `loop: [brief: false]` turns it off
(`coding-loop/FR-2164`). (check: packages/lagrange_loop/test/lagrange/loop/brief_turn_test.exs)

A turn's `cost` is its calls' USD at `loop: [budget: [prices:]]`, each call priced by its model (`coding-loop/FR-2166`; defaults from `Lagrange.Models`, list prices of 2026-11-03). `cost_gap` marks a turn whose `cost` and the CLI's `total_cost_usd` differ by more than 5% (`coding-loop/FR-2167`); weighted tokens (`coding-loop/FR-453`) stay the unit of caps.

A new field of the gate step struct, a new read of a `GATEHOUSE_` or
`LAGRANGE_` environment variable, or a new file under `ops/baselines/`
belongs to its owner change: a commit of the range names one of the
owners in `ops/lib/gates.ex` (`declare-gatehouse-settings-in-one-schema`,
`rebuild-the-gates-on-one-check-kernel`,
`declare-every-rule-in-one-registry`,
`guard-an-agents-writes-from-the-readonly-setting`,
`know-who-drives-the-loop`, `install-git-hooks-from-gatehouse-only`,
`run-every-agent-guard-from-one-hook-entry`,
`give-every-repository-one-gate-ladder-and-lane-worker`,
`run-lagrange-on-the-framework-preset`,
`admit-every-gate-run-through-one-seat`, `record-one-verdict-per-tree`,
`declare-the-blast-radius-policy`) in its `Change:` trailer, or the diff
edits that owner's change directory. (check: mechanism_freeze)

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

- A `level: platform` draft's proposal names two consumers, or one and a
  `Generic:` line stating a different product's use, the first by a file
  that exists, with `Cost:` and `Escape hatch:` lines; or says
  `one (incubating)` and names no `packages/<name>/lib` path.
  (`verification/FR-058`)
- `mix gatehouse.surface [--write]`, a `precommit` step (`Gatehouse.PackageSurface`, the kit half `Ops.KitSurface`): no new
  export or option that nothing outside the package uses, no rules held as
  data, and `Application` env read only in the package's Config module,
  against `packages/*/surface.baseline` and `options.ceiling`; a baseline row
  that no longer holds fails. Each public function is classed from the
  compiler's call data; a documented `own-package` function the baseline
  does not hold fails: add `@doc false` or `tier: :internal`.
- A module a product may name says so: `@moduledoc tier: :public` or
  `tier: :extension`. A text moduledoc with no tag is internal
  (`platform/FR-088`); `mix gatehouse.tier --surface` lists what is published.
- The `new_exports` source rule fails a public `def` the diff adds with no
  caller in `lib/` outside its module, unless it is `@impl`, `@doc false`,
  `tier: :internal`, a `callbacks:` behaviour's, or named in the package's
  usage rules.

## Naming

- Change ids: kebab-case, verb-led: `add-custom-domains`, not `domains` or `wip`.
- Capability directories are named for what they cover; the declarative ones
  match a domain kebab-cased. Each package's `config/config.exs`
  `ash_domains` is the authoritative list:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Lagrange.Accounts` | Token, User, Membership, Invitation, Event |
  | `engine` | `Lagrange.Engine` | Thread, Run, TenantAdmission, RunEvent, Gate, Stage |
  | `tenancy` | `Lagrange.Tenancy` | Tenant |
  | `metering` | `Lagrange.Metering` | ConsumptionRecord, AccountingGap, OffboardedTenant; `period_totals` feeds billing overage and settings usage |
  | `model-access` | `Lagrange.ModelAccess` | Credential, plus domain-module escape hatches |
  | `assets` | `Lagrange.Assets` | Asset, Tag, AssetTag |
  | `billing` | `Lagrange.Billing` | Plan, Subscription, SubscriptionCharge, CreditPack; ProviderEvent, UsageReport: history; paid via `LagrangePayments` |
  | `operators` | `Lagrange.Operators` | Operator, Token, AuditEvent: the platform's own staff, not customers |
  | `hosting` | `Lagrange.Hosting` | Project, Environment, SandboxRecord, Deployment and the application records: the sandbox, build and publish lifecycle |
  | `hosting-routing` | `Lagrange.Hosting.Routing` | DomainRegistration, ProjectLabel, CrawlerFile, AuthorizationRecord: labels, the certificate gate and the proxy route set |

  Domain-less capabilities are prose-primary, graded by their scenarios
  alone (`mix gatehouse.openspec.ash_sync` sees only `ash_domains`): `deployment`,
  `admin-console` (`packages/lagrange_admin_kit`), `web-shell` and `agents`
  (`Lagrange.Deliverables`).

  Read a requirement with `mix gatehouse.openspec.show <id|capability>`.
  There is no `preview`, `storage` or `adapters` capability.
- Requirement and scenario IDs are namespaced and **permanent**, in two
  namespaces (`NNN-FR-xxx`, `<capability>/FR-xxx`): [`domain.md`](domain.md).
- Scenario ids are addressable: `{#capability/requirement/S2}`, and a test
  that proves one carries `@tag scenario: "capability/FR-NNN/S2"`, the one key
  the archive check and `LagrangeTestKit.ScenarioReport` read. A product that
  names it otherwise sets `tests: [scenario_tags: [:its_tag]]`, which keys both.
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
- Every public action carries a `description`: it is introspectable, so it is how
  the DSL carries its own prose. Write it on the action, not as prose in the
  spec (Principle III). Never hand-edit an `<!-- ash-derived:start -->`
  region: change the resource and re-sync. (check: described_actions)
- Never use a dependency's API from memory: read its usage rules first.
  (unenforced)
- Load `ash-framework` before touching a resource, action, policy or
  migration; `phoenix-framework` before LiveView, HEEx, components,
  controllers or forms. They hold the upstream usage rules.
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
  present trap the code cannot show. Advisory sizes are 8 lines for
  the moduledoc of a file you touch (a guide with a code example passes at
  any length), a comment block of 12 lines, and one `⚠️` of at most 3 lines
  per block, before a present trap only. A state table can keep its length. Mark it `lint.comments:long` to suppress the advice. (check: source_rules)

## Web layer

- A live view follows a run or a resource through `LagrangeWeb.RunFeed`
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
## Hooks from other plugins

A `PreToolUse` hook Lagrange does not own can refuse a harmless read
because a path or a word appears in the command's text, or hold the call
past its timeout. `mix gatehouse.hooks.check` runs every `Bash` hook of
the project's and the user's settings and of the enabled plugins over
read-only commands and names each one that refuses
(`verification/FR-1052`). When a hook stops a read, run it; a hook it
names must be worked around, not argued with.
(check: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.hooks.check.ex)

The workarounds:

- Read a protected path with the Read tool, not `cat` in Bash.
- Commit with exactly one `git -C <checkout> commit`, not
  `cd <checkout> && git commit`.
- Write a file whose text quotes a guarded command with the Write tool,
  not a heredoc.
- Run a lane in a worktree prepared with its own `deps/`
  (`testing/FR-1028`), not on a shared `MIX_DEPS_PATH`.

## Path lists and their repository

A list of protected paths binds only its own repository, so a guard asks
before it matches a pattern: exit 1 means PATH, through `..` and symlinks, is
in no checkout of the list's repository, and the guard lets it pass
(`verification/FR-1141`).
(check: packages/gatehouse_openspec/test/claude_plugin_path_scope_test.exs)

```bash
"$CLAUDE_PLUGIN_ROOT/priv/claude_plugin/scripts/path-in-repo.sh" "$CLAUDE_PROJECT_DIR/.gatehouse.exs" "$PATH_TO_CHECK"
```

## Gates

The tiers, each step's place and the ratchets: [`gates.md`](gates.md). Every
limit row, its band and owner: `mix gatehouse.limits` (`testing/FR-059`).


Incubating packages (ADR 0013): a product's generic mechanism is its own
Mix project under `packages/`, listed under `incubating:` in the
product's `ops/layers.exs`, names no product module (`platform/FR-255`),
writes English text through gettext and has its own tests and
conformance kit. Gettext and the kit are unenforced.

## The eleven rules of the core

Decided in `keep-the-core-compact` (D2). A row marked (unenforced) is held
by review until the gate it names lands.

| Rule | Convention | Held by |
|---|---|---|
| 1 End-to-end | A package depends only on what its `lib` uses at runtime | `ops/layers.exs`; a `reaches` ceiling (unenforced) |
| 2 Mechanism, not policy | No product word, route or list in a package | `old_names`, `engine_names_no_product_word`; `product_names` (unenforced) |
| 3 A narrow waist | An extension point is a behaviour with a callback ceiling | `extension_points` (unenforced) |
| 4 Scoped to one tenant | An extension-tier handle takes a tenant scope, not a tenant id | the suites of rule 5 (unenforced) |
| 5 A contract suite | Each extension-tier behaviour has a conformance kit a product can run | `extension_points` (unenforced) |
| 6 Generic, not counted | A package holds a mechanism that names no product concept and a different product could use; product policy stays in the product (Principle XIII rule 1) | `verification/FR-058`; `platform/FR-255` |
| 7 Hyrum's law | Every module declares a tier | `api.snapshot` |
| 8 Written once | A fact is written once | `duplicates` (unenforced) |
| 9 Fitness functions | Every rule names its gate | this table |
| 10 Bulkheads | An extension's children run under its own supervisor | `extension_points` (unenforced) |
| 11 Versions and windows | An extension point declares `version/0`; a removal names a window | `extension_points` (unenforced) |
