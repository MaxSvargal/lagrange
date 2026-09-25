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
`openspec/specs/agents/spec.md`, four in `openspec/specs/model-access/spec.md` —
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

⚠️ **MEASURED 2026-09-11: 33 requirements were in that state** — 20 in
`openspec/specs/design/spec.md`, 13 in `openspec/specs/model-access/spec.md`,
all of them Spec Kit ids carried across by the migration and never re-headed.
Five in-flight MODIFIED blocks were pointing at them and reading as orphans.
The prefix was added to all 33 by `drain-the-unarchived-backlog` task 3.4; no
requirement text, id, or scenario changed, which is why it was done as a direct
edit to the source of truth rather than through a change. Repairing a heading so
the parser can see a requirement is **not** an amendment; changing what a
requirement says still is, and still goes through archiving.

Making them visible immediately surfaced three real defects in
`remediate-architecture-review` that the parser had been unable to report.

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
- Capability directories are named for what they cover. Nine are declarative and
  match a domain kebab-cased; one is not. For the declarative nine,
  `config/config.exs`'s `ash_domains` is the authoritative list — do not invent
  one:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Axonn.Accounts` | Token, User, Membership, Invitation, Event |
  | `agents` | `Axonn.Agents` | Thread, AgentRun, TenantAdmission, RunEvent, DecisionGate, RunStage |
  | `sandbox` | `Axonn.Sandbox` | includes `Project` — there is no `projects` capability |
  | `tenancy` | `Axonn.Tenancy` | Tenant |
  | `metering` | `Axonn.Metering` | ConsumptionRecord, AccountingGap |
  | `routing` | `Axonn.Routing` | DomainRegistration, AuthorizationRecord |
  | `model-access` | `Axonn.ModelAccess` | Credential, plus domain-module escape hatches |
  | `design` | `Axonn.Design` | Variant |
  | `assets` | `Axonn.Assets` | Asset, Tag, AssetTag (`store-project-assets` 3.1) |

  The studio surface has no domain. `Axonn.Studio` is deliberately not
  one — it is the composition module `axonn_web` calls and owns no resource — but
  the surface a person looks at still makes promises, so it is seeded as seven
  sibling capabilities that hold them: `studio-shell`, `studio-transcript`,
  `studio-composer`, `studio-canvas`, `studio-editing`, `studio-application`
  and `studio-settings` (split by `split-the-studio-spec`, OPEN-031). They share
  the `studio/FR-NNN` namespace: the prefix names the namespace, not the
  directory. Per Principle VIII that guarantee is the weaker one, carried by
  tests rather than by the DSL. It is also unreachable by the derived-region
  gate: `mix openspec.ash.sync` iterates `ash_domains` and derives each capability
  name from a domain, so a domain-less capability is invisible to it. MEASURED
  2026-09-10, the sync report names nine capabilities -- accounts, agents,
  assets, design, metering, model-access, routing, sandbox, tenancy -- and
  no `studio-*` sibling is among them. ⚠️ It said eight until `Axonn.Assets` was added to
  `ash_domains` and this table was not, which is the drift the count is here to
  make visible: the sync report is derived and this page is not. A prose-primary capability is graded by its scenarios alone.

  The eleventh is `deployment`, also domain-less: what a production install is
  and the steps it runs from the release. It is prose-primary for the same reason.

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
  the DSL carries its own prose.
- Globally unique values for identity attributes in tests; the suite runs
  concurrently.
- Consult usage rules before using a dependency's API. Never assume framework
  behavior from memory — `mix usage_rules.search_docs` exists for this.

## Web layer

The studio surface in `apps/axonn_web` is layered, and dependencies point down
only. The reasons are in
[ADR 0005](../../openspec/adr/0005-the-studio-web-surface-is-layered.md).

| Layer | Where | Owns | Must not |
|---|---|---|---|
| L4 shell | `live/studio_live.ex` | mount, params, routing to slices, root render | re-implement a slice |
| L3 slice | `live/studio/<feature>.ex`, `@behaviour AxonnWeb.Live.Studio.Slice` | one assign prefix, its subscriptions and domain calls | render |
| L2b presenter | beside its slice or component | pure domain-to-view mapping | hold a socket or a process |
| L2 component | `components/studio/**` | typed `attr`/`slot` in, HEEx out | take a socket, `assign`, call `Axonn.*` at runtime, reference `AxonnWeb.Live.*` |
| L1 kit | `components/ui/*`, `core_components.ex` | styling primitives | know the studio |

- A LiveComponent is allowed only for measured diff isolation with no state of
  its own (`TranscriptRow`) or a self-contained form whose events never leave
  it. Anything that subscribes, calls the domain or shares state is a slice.
- Comments: the moduledoc states the job, the contract and the FR ids.
  Reasoning is linked by change and decision id, never restated. ⚠️ traps stay
  at 3 lines or fewer. History and dated MEASURED blocks belong to the change
  that measured them.

Gates:

- `boundary` compiler: components call no `Axonn.*` at runtime and reference no
  `AxonnWeb.Live.Studio`.
- `design.lint` `component_has_no_socket`: components take no socket.
- `design.lint` `component_declares_attrs`: components read only declared
  assigns.
- `design.lint` `live_component`: LiveComponents under `components/studio` are
  allowlisted.
- `apps/axonn_web/studio-surface.ceiling`: per-file lines, comment lines and
  counted hits never grow without an edit to the row. A new file needs a row.
- `AxonnWeb.Live.Studio.Slice`: two slices claiming one event is a
  `CompileError`.

## Testing

Principle IX in one line: a test is evidence only when its expected result comes
from somewhere other than the implementation it judges. Three consequences the
`config.yaml` rules state and this section details.

**Properties over examples.** No dependency work is needed — `stream_data`
arrives transitively with `ash` in every app and is declared directly in
`axonn_web` — so `use ExUnitProperties` is available wherever you are already
writing tests. Behavior you can phrase as "for all
X, Y holds" — normalization, ordering, idempotence, round-trips, quota
arithmetic, hostname and slug handling — is a `property`, not a table of
examples. An example table is satisfiable by an implementation that memorized the
table; a generator is not. `apps/axonn/test/axonn/routing/hostname_normalization_test.exs`
is the counter-case and says why in its own moduledoc: where the interesting
inputs are a small hostile alphabet, a seeded loop beats a generator. Say that in
the test when you choose it.

**Fault injection is per change, not only per week.** Before a task is done,
break the logic the task authored — invert a comparison, drop a guard, return
the wrong branch — run the scoped test file, and confirm it goes red. Restore,
and record in `tasks.md` what you broke and which test caught it. A mutant that
survives means the suite is asserting your implementation rather than the
requirement, and the fix is a better oracle, not more coverage. The weekly
mechanical sweep in the table below stays what it is: a trend on the whole
suite, off the critical path. Both now have a tool. `mix mutants.check` fails
`mix verify` when a behavior-changing task is ticked with no record, and
`mix mutants.sweep` measures the suite independently of anyone claiming it
works. Read what the first one catches precisely: a missing *record*, not a
missing injection. No parser can tell those apart, which is the whole reason
the sweep exists beside it.

**The record grammar.** The injection happens in a working tree nobody keeps, so
the record in `tasks.md` is the only trace it left, and it has a fixed shape a
parser reads rather than prose a reader judges. Two lines, indented under the
task they belong to, written when the box is ticked:

```
- [x] 3.2 Reject a hostname label longer than 63 characters
  Fault-injection: apps/axonn/lib/axonn/routing/hostname.ex -- flipped `<=` to `<` in label_ok?/1
  Caught-by: apps/axonn/test/axonn/routing/hostname_test.exs:41 -- "rejects a 64-character label"
```

`Fault-injection:` names a path in the tree and, after ` -- `, the edit you made
to it — the mutant, specific enough that a reader could reproduce it. `Caught-by:`
names the test file, optionally `:line`, and after ` -- ` the test's name. Both
keys are hyphenated so the key itself holds no space, and both use ` -- ` rather
than a colon as the separator: the one-line form of this grammar also lives in
`openspec/config.yaml`'s `rules.tasks`, and a plain YAML scalar cannot contain
`": "` — a lesson this repo learned by breaking the file on 2026-09-03.

Record the fault that the test actually caught. If the first mutant you tried
survived, that is the finding, not a false start: fix the oracle, then record the
fault against the strengthened test. A record for a mutant no test ever ran
against is the ritual this grammar is most exposed to, and the sweep is what
independently checks it.

**Behavior-changing is the default; the marker is an opt-out.** A task that
needs no record says so, with a reason, anywhere in its own block:

```
- [x] 2.1 Define the record grammar in one place and point at it from the
  other {no-behavior: prose and one config rule; no logic to inject a fault into}
```

`mix mutants.check` reads that marker and nothing else about intent. The
direction is the whole decision, so it is worth stating why: an opt-IN marker
(`{behavior}` on the tasks that change behavior) is forgettable **in silence** —
forget it and the task needs no record, which is exactly the hole the gate
exists to close. Forgetting an opt-out costs a red gate instead. The reason is
mandatory, and an empty one is its own finding, so the opt-out cannot decay into
a reflex suffix.

Three alternatives were rejected:

- *Infer it from the diff.* `mix mutants.check` reads `tasks.md` and nothing
  else — no git, no compilation — because a gate on the critical path that
  shells out to git is a gate that behaves differently in a worktree, in CI and
  in a fresh clone. A diff also answers the wrong question: touching `lib/` is
  not the same as changing behavior, and a config edit can change plenty.
- *A flag on the `## N.` section heading.* Cheaper to write and too coarse to be
  true: a section that mixes a doc task with an implementation task gets the
  wrong answer for half of it. It is also invisible at the line where the tick
  happens, which is the moment the author is deciding.
- *A separate file listing the behavior-changing task ids.* A second source of
  truth for something `tasks.md` already states, and it drifts the first time
  someone renumbers.

⚠️ Note the direction inverts what task 2.3 of `prove-the-suite-catches-faults`
literally asked to verify — that clause was drafted assuming an opt-in marker,
which its own instruction ("a marker an author cannot forget silently") rules
out. The instruction won.

**Browser tests assert business process, not appearance.** The suite in
`apps/axonn_web/test/axonn_web/browser/` runs `phoenix_test_playwright` against
the real product. What it asserts is the journey a user actually runs — sign in,
create the organization, send the brief, watch the frame arrive, edit the element
— stated as acts and the state the product must claim after each act. What it
must not assert is a picture. Golden screenshots and pixel diffs were ruled out
by the `studio-surface-system` proposal and stay ruled out: they go red on a font
rendering shift and stay green on a flow that no longer works, so they cost
attention where there is no defect and spend none where there is.

⚠️ The replacement WAS conformance against a published value — the token
snapshot, a computed style, measured geometry, a WCAG threshold — and a suite of
modules read rendered appearance that way. That whole class has been withdrawn:
a browser test here now asserts what the system DOES (state, data flow, keyboard
operability, focus order, ARIA exposure, persistence, streaming, timing) and
never how it is drawn. A rendered-appearance question belongs in `mix
design.lint` and in the source of the tokens, not in a test that measures a
pixel.

**Flake is a defect in the test.** A browser test that fails intermittently is
not a slow machine, it is a missing predicate. Wait on the state the product will
be in, never on a sleep, a retry-to-green or a raised timeout — those convert a
real signal into a slower green. Where the predicate genuinely cannot be stated,
delete the assertion and say so, rather than leaving a test the team learns to
re-run. `apps/axonn_web/test/axonn_web/browser/agent_chat_preview_journey_test.exs`
and `apps/axonn/test/axonn/design/variant_selectability_test.exs` carry the
worked examples in their moduledocs.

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
  stale built assets, the vendored Tailwind build, `design.lint`, gettext
  extraction and `openspec.ash.sync --check`. Each is cheap on a warm `_build`,
  and each guards a defect in the diff being written: by push time the commit
  that explains it is several commits back.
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
  `.githooks/pre-push` runs it for every push, and `prepush` and `verify` run
  it too. Before this, nine of `precommit`'s eighteen steps graded the
  process and each commit paid for all of them.
- **`prepush` adds the suites, and only a push to `main` runs it.** Until
  2026-09-09 every push ran the full suite, taxing feature branches that
  nobody was merging yet. Other pushes get `openspec.check` and `precommit`.
- **Sobelow runs in `prepush`, not on commit** (operator, 2026-09-25). A
  commit-time scan held every commit on one pre-existing finding. It fails at
  medium confidence or above. A reviewed false positive is a row in
  `apps/axonn/SOBELOW-SKIPS.md` and a fingerprint in `.sobelow-skips`.
- **The suites run side by side, not partitioned.** Measured 2026-08-23:
  four `apps/axonn` partitions took 40s against 132s serial. The
  `:machine_global` tier sweeps the whole Postgres cluster, though, and run
  beside the partitions it deleted their sandboxes (17 failures).
  `ExSandbox.Egress.SupervisionTest` also flaked under eight BEAMs, and a gate
  that flakes under its own load gets `--no-verify`. The two apps do overlap:
  each gets its own Postgres container, and the load-sensitive graders carry
  `:soak`. Measured 2026-09-17: 4036/4036 and 1682/1682 side by side, about
  six minutes against eleven serial.
- **`:machine_global` is excluded from `prepush`.** Measured 2026-09-03: 117
  tests in about 251s, against 109s for the other 2202 tests in `apps/axonn`.
  CI runs `--only machine_global:true` as its own shard, the exact complement.
  Use the value form `machine_global:true`: a bare tag would also exclude a
  test marked `machine_global: false` and run it nowhere.
- **The build lock is keyed on the path string.** The two apps share one
  `_build` safely. Worktrees that symlink one `_build` do not, so clone it
  with `cp -Rc`.
- **`verify` is the agent loop's per-iteration gate.** It is `prepush` minus
  Sobelow and the suites, which the loop runs scoped as `verify.change`, plus
  `mutants.sweep --check-targets`. There is no credo: the repo has no
  `.credo.exs`, and credo's defaults are noise.
