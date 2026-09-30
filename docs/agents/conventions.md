# Axonn — project conventions

The detail behind the rules `openspec/config.yaml` injects: stack, layout, naming,
Elixir conventions and the gate tiers.
`openspec/principles.md` states what must be complied with; this file elaborates
how. `openspec/config.yaml`'s `context:` and `rules:` carry the subset an agent
must have without going looking, and that subset is delivered into every artifact
prompt — nothing here is. Read this when you need the detail; rely on
`config.yaml` for the rules you cannot afford to miss.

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
| Agents | Jido (signals), `ash_jido` |
| Database | PostgreSQL everywhere — cloud and desktop, one engine |
| HTTP client | Req (`req_cassette` for recorded interactions) |
| Property testing | `stream_data` |
| Feature testing | `phoenix_test`, `phoenix_test_playwright` driver |

`ash_ai` is gone, not omitted: D106 removed it, and the tombstone at
`apps/axonn/mix.exs:124` says why — it was the only route to `req_llm`, the
direct-API backend that used `req_llm` was deleted, and nothing here uses
`vectorize`, an MCP server, `ash_ai` tools or a prompt-backed action.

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
them.

### Write the SHALL in the body, not only in the header

`openspec validate --strict` warns when a requirement's RFC-2119 keyword appears
only in its `### Requirement:` header. Put a `SHALL` or `MUST` sentence in the
body too. The header names the rule; the body is what a reader is held to, and a
body that only narrates leaves the obligation in a title nobody quotes.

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
Recorded by `drain-the-unarchived-backlog` task 2.6.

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
enforced by `.loop/run.sh`, not by this file.

## Naming

- Change ids: kebab-case, verb-led — `add-custom-domains`, not `domains` or `wip`.
- Capability directories are named for what they cover. Eleven are declarative and
  match a domain kebab-cased; one is not. For the declarative eleven,
  `config/config.exs`'s `ash_domains` is the authoritative list — do not invent
  one:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Axonn.Accounts` | Token, User, Membership, Invitation, Event |
  | `agents` | `Axonn.Agents` | Thread, AgentRun, TenantAdmission, RunEvent, DecisionGate, RunStage |
  | `sandbox` | `Axonn.Sandbox` | includes `Project` — there is no `projects` capability |
  | `tenancy` | `Axonn.Tenancy` | Tenant |
  | `metering` | `Axonn.Metering` | ConsumptionRecord, AccountingGap; `period_totals` is what billing's overage and the settings usage read (`bill-tenants-for-plans-and-tokens`) |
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
  scripts. A blueprint listing overlays the compiled catalog and never edits a
  blueprint.

  The twelfth is `deployment`, also domain-less: what a production install is
  and the steps it runs from the release. It is prose-primary for the same reason.

  `admin-console` is domain-less too: the admin app (`apps/axonn_admin`), its
  origin, its session and the rules every admin screen follows. It owns no
  resource; its screens act on other domains' resources as an operator, so
  its scenarios are graded by tests, not by a derived region.

  There is no `preview`, `billing`, `storage`, `adapters`,
  `observability` or `verification` capability. Those are prose-primary or do not
  exist yet; seeding one is a change, not a directory.
- Requirement and scenario IDs are namespaced and **permanent**: `008-FR-013a`
  keeps its prefix wherever it lands. Never renumber.
- Two ID namespaces exist, and picking the wrong one falsifies the record:
  - `NNN-FR-xxx` — a Spec Kit spec stated it; the OpenSpec spec carries it
    forward unchanged.
  - `<capability>/FR-xxx` — no Spec Kit predecessor. Found while building, first
    stated in the capability spec. Matches the scenario addressing form already
    in use (`{#capability/requirement/S2}`).

  Attaching a `NNN-` number to a requirement that spec never made credits it with
  a decision it did not take. Seeding `model-access` produced seven of these:
  buffer integrity, the telemetry seam, and row placement are all things `015`
  never said.

  `openspec/CROSSOVER.md` reads this distinction the other way round: a capability
  spec carrying `NNN-FR-xxx` has taken that Spec Kit bundle's requirement over,
  and one carrying only `<capability>/FR-xxx` has taken nothing over.
- Scenario ids are addressable: `{#capability/requirement/S2}`, and tests tag
  `@tag criterion: "..."` so coverage is computable and repeat failures are
  fingerprintable.
- Migrations: `mix ash.codegen <descriptive_lower_snake_case>`.

## Elixir conventions

- Domain behavior through code interfaces, never hand-built queries at call sites.
- The database filters, sorts, counts and limits, never Elixir. `Ash.read!` or
  a `list_*` interface piped into `Enum.filter`/`sort_by`/`count`/`take` on the
  rows' fields is the anti-pattern Ash's
  [Working with LLMs](https://hexdocs.pm/ash/working-with-llms.html) guide
  names. Use a read action's filter, a preparation, an aggregate, a calculation
  or `exists/2` instead. Load relationships with `load:`, never `Ash.get` in a
  loop.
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
  an `<!-- ash-derived:start -->` region: change the resource and re-sync.
- Consult usage rules before using a dependency's API. Never assume framework
  behavior from memory — `mix usage_rules.search_docs` exists for this.
- Touching a resource, action, policy, calculation, aggregate or migration:
  load the `ash-framework` skill first. Touching LiveView, HEEx, components,
  controllers or forms: load `phoenix-framework`. They hold the upstream usage
  rules, kept out of `CLAUDE.md` because they cost ~16k tokens in every session.
- HTTP goes through `Req`. Never add `:httpoison`, `:tesla` or `:httpc`.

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
| L1 kit | `components/ui/*`, `core_components.ex` | styling primitives | know the studio |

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
  id; the id is the link to the rule, and history is in git. Budget: a
  moduledoc of 40 lines in `lib` and 25 in `test`, a comment block of 12
  lines, and one `⚠️` of at most 3 lines per block, before a present trap
  only. `mix lint.comments` enforces it; `apps/*/prose.ceiling` only goes
  down. A block that must stay long (a state table) carries
  `lint.comments:long`.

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
  (`design.lint` `bespoke_button_layer`).
- A selectable list row is `ax-row`, selected through `aria-current` or
  `aria-selected`. A floating surface or role border is drawn with
  `ax-hairline`.
- Tailwind v4 has no `tailwind.config.js`; keep the `@import`/`@source` lines at
  the top of `assets/css/app.css`.
- Only the `app.js` and `app.css` bundles exist. Import vendor code into them.
  Page JavaScript is a colocated hook
  (`<script :type={Phoenix.LiveView.ColocatedHook}>`), never a plain inline
  `<script>`.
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
  counted hits never grow without an edit to the row. A new file needs a row.
- `AxonnWeb.Live.Studio.Routes`: two panes claiming one event is a duplicate
  key in a map literal, a warning that `--warnings-as-errors` fails.

Browser errors and the frame origin:

- The frame origin (`AxonnWeb.FrameEndpoint`) stays write-free: no session,
  no parsers, no route that accepts a report (`studio/FR-152`). A preview's
  errors leave by `postMessage` to the Studio page that frames it, and Studio
  sends them over its own LiveView socket as `client_error`
  (`AxonnWeb.Live.Studio.ErrorPane`). Never add an intake route to the frame
  origin: agent-authored script runs there.
- The reporters: `assets/js/inspector/frame.js` in a design's frame (`fault`,
  `console_error`); `priv/scaffold/inspector.js` in a materialized
  application, inlined only behind the dev-only `:studio_inspector` flag, so
  nothing published runs it; `assets/js/studio/error_reporter.js` for Studio
  itself, which `app.js` wraps every hook in. None changes the page it
  watches, and none is written into a design's document.
- The server decides whose an error is: the tenant from the socket, the
  variant and run from the canvas item it placed. A report's own ids are
  ignored, and an item the socket did not place is dropped.

## Testing

Moved to [`testing.md`](testing.md), "What makes a test evidence": Principle IX,
properties over examples, fault injection and its record grammar, the
no-behavior marker, browser journeys, flake.

## Gates

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit`, `mix openspec.ash.sync --check` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs`, fault injection on the logic the iteration authored |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots, browser journeys for the user-visible flows the change touches |
| T3 | per change | `mix openspec.ash.verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | trial merge with main, re-run T2 |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings are failures. An unexpected migration is a specification
violation, not a routine regeneration.

### Which gate runs what

`mix.exs` names the steps; this is why they sit where they do
(`check-the-product-at-commit-and-the-process-at-push`).

- **`precommit` checks the product, on every commit.** Compile with warnings as
  errors, unused lock entries, formatting, the frozen `docs/legacy/` corpus,
  stale built assets, the vendored Tailwind build, `design.lint`, the history
  lint `lint.comments`, gettext extraction and `openspec.ash.sync --check`.
  Each is cheap on a warm `_build`, and each guards a defect in the diff being written: by push time the commit
  that explains it is several commits back.
- **Six `precommit` steps are scoped to the diff.** `format`, `assets.stale`,
  `vendor_tailwind`, `design.lint`, `lint.comments` and `gettext` run on the
  changed files, or skip when no changed file can affect them
  (`Axonn.DiffScope`, fed by `Axonn.ChangedFiles`). When the diff cannot be
  read, a step runs whole. `prepush` runs all six over the whole tree.
- **Only a Claude Code session's commit runs `precommit`.** The `elixir`
  plugin's hook runs it; `.githooks/` has only `commit-msg` and `pre-push`. A
  commit made outside a session is first checked at the push to `main`.
- **Every step is a check, never a mutation.** `mix format` and `mix
  deps.unlock --unused` rewrite the tree and exit 0, so as gate steps they
  cannot fail. CI throws the working tree away, so with those forms it
  silently reformatted, pruned `mix.lock` and reported a pass.
- **`test` is not in `precommit`.** The `elixir` Claude Code plugin runs
  `precommit` on every `git commit`; with the suite in it, each commit waited
  about three minutes (measured), which pushes towards fewer, larger commits.
- **`mix openspec.check` checks the process, once per push.** OpenSpec shape
  and validity, requirement ids, `status:`, spec evidence, fault-injection
  records, contract-test location, `docs.refs`, `docs.links`, archived scenario
  promotion, the tier table in `testing.md` and `debugging.md`. It reads
  `openspec/` once and reports every failing check together.
  It runs once per push: `.githooks/pre-push` runs it for a push to any other
  branch, and `prepush` runs it for a push to `main`. `verify` runs it too.
  Before this, nine of `precommit`'s eighteen steps graded the
  process and each commit paid for all of them.
- **No step runs twice on one path** (commit, non-trunk push, trunk push,
  loop). `openspec_check_wiring_test.exs` expands each path to its flat step
  list and fails on a repeat.
- **`prepush` adds the suites, and only a push to `main` runs it.** Until
  2026-09-09 every push ran the full suite, taxing feature branches that
  nobody was merging yet. Other pushes get `openspec.check` alone: the product
  half already ran on each commit.
- **Sobelow runs in `prepush`, not on commit** (operator, 2026-09-25). A
  commit-time scan held every commit on one pre-existing finding. It fails at
  medium confidence or above. A reviewed false positive is a row in
  `apps/axonn/SOBELOW-SKIPS.md` and a fingerprint in `.sobelow-skips`.
- **The suites run side by side, not partitioned.** Measured 2026-08-23:
  four `apps/axonn` partitions took 40s against 132s serial. The
  `:machine_global` tier sweeps the whole Postgres cluster, though, and run
  beside the partitions it deleted their sandboxes (17 failures).
  `ExSandbox.Egress.SupervisionTest` also flaked under eight BEAMs, and a gate
  that flakes under its own load gets `--no-verify`. The lanes do overlap:
  each gets its own Postgres container, and the load-sensitive graders carry
  `:soak`. Measured 2026-09-17: 4036/4036 and 1682/1682 side by side, about
  six minutes against eleven serial.
- **`:machine_global` is its own `prepush` lane.** The tier sweeps the whole
  Postgres cluster, but a lane is its own `mix test` invocation and so gets
  its own container, so the sweep cannot reach another lane's sandboxes.
  `prepush` runs three lanes side by side: `apps/axonn` with `--exclude
  machine_global:true`, `apps/axonn` with `--only machine_global:true`, and
  `apps/axonn_web` with `AXONN_REQUIRE_BROWSER`, `AXONN_A11Y` and
  `AXONN_SOAK` set (`side_by_side_lanes/1` in `mix.exs`). Measured
  2026-09-03, alone: 117 tests in about 251s, against 109s for the other
  2202 tests in `apps/axonn`; the three lanes together are not measured yet.
  CI runs `--only machine_global:true` as its own shard too. Use the value
  form `machine_global:true`: a bare tag would also exclude a test marked
  `machine_global: false` and run it nowhere.
- **Each app runs its own `test` alias, in its own directory.** A task runs
  once per Mix project, and a root `mix test` runs both apps' aliases in the
  umbrella's context, so each alias reruns its task with `--suite-dir`, and
  `prepush` shells out once per lane, with a log per lane.
- **Every suite run gets its own Postgres.** `:real_schemas` truncates every
  public table and commits, so two runs sharing one database delete each
  other's rows.
- **`apps/axonn_web`'s `test` builds assets only when the run needs them.**
  The browser suite asserts on the bundle, not on compiled code: colocated
  hooks are extracted at compile time and bundled into `app.js`. So `mix
  axonn_web.test.assets` builds when a bundle is stale or the run selects a
  browser test. `mix setup` fetches the npm tree and Playwright's
  `chromium-headless-shell`; `mix test` never downloads.
- **`pre-push` checks the workflow files first, on every push.** GitHub runs
  no job from a workflow file it refuses, and the run still lists as an
  ordinary red X: a gate that is off looks like one that fails.
  `test/repo_drift_test.sh` holds the detector.
- **`pre-push` unsets git's hook environment before any step.** Git exports
  `GIT_DIR`, `GIT_INDEX_FILE` and the rest into every hook. Inherited by `mix
  test`, they point the suites' temporary repositories at this repository and
  let a test write its index.
- **A push to `main` needs ssh keepalives.** Git reads the remote's refs and
  then holds the connection idle through `prepush`; without keepalives the push
  dies with exit 141 (SIGPIPE), prints no error and transfers nothing. Push
  with `GIT_SSH_COMMAND="ssh -o ServerAliveInterval=20 -o
  ServerAliveCountMax=200"`, then check that `git rev-list --count
  origin/main..HEAD` is 0.
- **The build lock is keyed on the path string.** The two apps share one
  `_build` safely. Worktrees that symlink one `_build` do not, so clone it
  with `cp -Rc`.
- **`verify` is the agent loop's gate 30.** It is `format --check-formatted`,
  `deps.unlock --check-unused`, `openspec.ash.sync --check` and
  `openspec.check`. It does not compile, because gate 10 has just run
  `compile --warnings-as-errors`, and the loop runs the suites scoped as
  `verify.change` (gate 50). `mutants.sweep --check-targets` runs in
  `prepush`. There is no credo: the repo has no `.credo.exs`, and credo's
  defaults are noise.
- **Each path's median, MEASURED 2026-09-26** before and after
  `keep-only-the-process-checks-that-catch-defects` (its `research.md`, 1.1
  and 7.3). The after run was taken at load average 16, so it is an upper
  bound.

  | path | before | after |
  | --- | --- | --- |
  | `precommit`, clean tree | 10.07s | 2.07s |
  | pre-push, other branch | 13.42s | 5.18s |
  | pre-push to `main`, before `prepush` | 6.49s | 5.38s |
  | loop 10, compile | 1.53s | 2.00s |
  | loop 20, derived write | 2.22s | 1.55s |
  | loop 30, `verify` | 5.77s | 8.19s (6.61s of it `openspec.check` under load) |
  | loop 50, `verify.change`, no app touched | 1.55s | 1.40s |

## Measurements

The counts and incidents behind the rules above, kept apart so that a reader
who wants the rule reads the rule first.

### Unheaded requirements ("A requirement's heading is `### Requirement: `")

⚠️ **MEASURED 2026-09-11: 33 requirements were in that state** — 20 in `openspec/specs/design/spec.md`, 13 in `openspec/specs/model-access/spec.md`, all of them Spec Kit ids carried across by the migration and never re-headed. Five in-flight MODIFIED blocks were pointing at them and reading as orphans. The prefix was added to all 33 by `drain-the-unarchived-backlog` task 3.4; no requirement text, id, or scenario changed, which is why it was done as a direct edit to the source of truth rather than through a change.

Making them visible immediately surfaced three real defects in `remediate-architecture-review` that the parser had been unable to report.

### The sync report cannot see a domain-less capability ("Naming")

MEASURED 2026-09-10, the sync report names nine capabilities -- accounts, agents, assets, design, metering, model-access, routing, sandbox, tenancy -- and no `studio-*` sibling is among them. ⚠️ It said eight until `Axonn.Assets` was added to `ash_domains` and this table was not, which is the drift the count is here to make visible: the sync report is derived and this page is not.
