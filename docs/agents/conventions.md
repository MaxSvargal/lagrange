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
- Capability directories are named for what they cover. Eight are declarative and
  match a domain kebab-cased; one is not. For the declarative eight,
  `config/config.exs`'s `ash_domains` is the authoritative list — do not invent
  one:

  | Capability | Domain | Notes |
  |---|---|---|
  | `accounts` | `Axonn.Accounts` | Token, User, Membership, Invitation, Event |
  | `agents` | `Axonn.Agents` | Thread, AgentRun, TenantAdmission, RunEvent, DecisionGate, RunStage |
  | `sandbox` | `Axonn.Sandbox` | includes `Project` — there is no `projects` capability |
  | `tenancy` | `Axonn.Tenancy` | Tenant, SchemaRollout, TenantRolloutState |
  | `metering` | `Axonn.Metering` | ConsumptionRecord, AccountingGap, GatingCounter |
  | `routing` | `Axonn.Routing` | DomainRegistration, AuthorizationRecord |
  | `model-access` | `Axonn.ModelAccess` | Credential, plus domain-module escape hatches |
  | `design` | `Axonn.Design` | Variant |

  The ninth is `studio`, and it has no domain. `Axonn.Studio` is deliberately not
  one — it is the composition module `axonn_web` calls and owns no resource — but
  the surface a person looks at still makes promises, so the capability is seeded
  and holds them. Per Principle VIII that guarantee is the weaker one, carried by
  tests rather than by the DSL. It is also unreachable by the derived-region
  gate: `mix openspec.ash.sync` iterates `ash_domains` and derives each capability
  name from a domain, so a domain-less capability is invisible to it. MEASURED
  2026-09-01, the sync report names eight capabilities and `studio` is not among
  them. A prose-primary capability is graded by its scenarios alone.

  There is no `deploy`, `preview`, `billing`, `storage`, `adapters`,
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
- Authorization is Ash policies only. No layer reimplements an authorization
  decision.
- Reusable changes, validations, preparations, checks live in named modules.
- Every public action carries a `description` — it is introspectable, so it is how
  the DSL carries its own prose.
- Globally unique values for identity attributes in tests; the suite runs
  concurrently.
- Consult usage rules before using a dependency's API. Never assume framework
  behavior from memory — `mix usage_rules.search_docs` exists for this.

## Gates

| Tier | Runs | What |
|---|---|---|
| T0 | every iteration | `mix precommit`, `mix openspec.ash.sync --check` |
| T1 | every iteration | tests scoped to touched domains, properties at low `max_runs` |
| T2 | per change | tenancy + policy matrices, `mix ash.codegen --check`, contract snapshots |
| T3 | per change | `mix openspec.ash.verify --strict`; LLM evaluator on prose residue only |
| T4 | pre-merge | trial merge with main, re-run T2 |
| — | nightly | full properties, fuzzing, chaos, soak |
| — | weekly | fault-injection audit, escape rate, judge calibration |

Compiler warnings are failures. An unexpected migration is a specification
violation, not a routine regeneration.
