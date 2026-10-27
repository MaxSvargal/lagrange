# Codemap

Where things live, so you can open the right file before you search. Capability
names: [`conventions.md`](conventions.md), "Naming"; domains: `ash_domains` in `config/config.exs`.

## `apps/axonn` and `packages/axonn_platform` — the platform (`Axonn.*`)

Each domain is `lib/axonn/<dir>/<dir>.ex` (or `lib/axonn/<dir>.ex`); resources sit
beside it, with `changes/`, `checks/`, `validations/`, `workers/` subdirectories.
Rows marked (P) are in `packages/axonn_platform/lib/axonn`, the rest in
`apps/axonn/lib/axonn`.

| Dir | Files | What lives there | Capability |
|---|---|---|---|
| `design/` | 234 | Design runs: lanes and variants (`variant.ex`, `lanes/`), the design CLI port (`port/`), site capture (`capture/`, `template_capture.ex`), references and Refero (`reference/`, `refero/`), templates (`template/`, `template_page/`, `templates/`), the item catalog (`catalog.ex`, `items.ex`), materializing a design into code (`materializer/`), `render/`, `skills/` | `design`, `design-*` |
| `engine/` | — | Not here: the run engine is `packages/axonn_engine` (below); the app configures it under `:axonn_engine` and starts `Axonn.Engine.Supervisor` | `agents`, `agents-*` |
| `build/` | 28 | The build product: its pipeline declaration (`pipeline.ex`), the planner, coder and verifier roles (`roles/`), the run plan (`run_plan.ex`), briefing, proof, the fullstack handoff, and the engine's seam modules (`lifecycle.ex`, `prompts.ex`, `profiles.ex`, `observer.ex`, `restore.ex`) | `agents-*` |
| `hosting/` | 73 | Projects and their sandboxes (`Axonn.Hosting`): provisioning, BEAM sandboxes (`beam/`), publishing (`publish/`, proving through `publish/prover.ex`), the sandbox actor (`actor.ex`), generated-app credentials, schema and migrations, the compile and route probes (`probe.ex`), the data store, network grants, the status watcher | `sandbox` |
| `accounts/` (P) | 64 | Users, auth, invitations, memberships, organizations, notifications | `accounts` |
| `routing/` | 35 | Hostnames → environments, domain verification, certificates | `routing` |
| `tenancy/` (P) | 30 | Tenant identity and isolation, cross-tenant Oban plumbing (`fair_engine.ex`, `workers/`) | `tenancy` |
| `operators/` (P) | 25 | Platform staff who use the admin app | `operators` |
| `billing/` (P) | 16 | Plans, subscriptions, provider events (Stripe, a fake) | `billing` |
| `storage/` (P) | 12 | The only module that runs `git` (`repository.ex`), workspaces, object storage, content sniffing | none |
| `verification/` (P) | 3 | Recorded check violations (`Axonn.Verification.Violation`) and the platform recorder | `verification` |
| `effects/` + `effects.ex` (P) | 6 | The transactional outbox of declared side effects (`platform/FR-021`): `Run` rows, their `RunEffect` job, retention (`:prune`); the `effects` section is in `packages/axonn_resource` | `platform` |
| `observability/` | — | Not here: `packages/axonn_observability` (below); its tables' migrations and snapshots stay in `apps/axonn/priv` | `observability` |
| `webhooks/` + `webhooks.ex` (P) | 15 | Signed outbound webhooks and verified inbound ones (`webhooks/FR-001`..`FR-004`): endpoints, deliveries and their `:deliver_webhook` effect, signing, inbound sources and receipts; the engine's outward events are `engine/event_catalogue.ex` | `webhooks` |
| `http/` + `http.ex` (P) | 2 | The capped HTTP client (`Axonn.Http`) and where an outbound request may go (`http/destination.ex`) | none |
| `assets/` (P) | 9 | Project assets and tags | `assets` |
| `metering/` (P) | 9 | The consumption ledger and bounds; delegated and image consumption: `model_access/consumption.ex` | `metering` |
| `studio/` + `studio.ex` | 40 | The composition module `axonn_web` calls; owns no resource: conversations, the design flow, environments, template editing | `studio-*` |
| top-level `*.ex` | — | `application.ex`, `release.ex`, `repo.ex`; `scope.ex` and `resource.ex` are in `packages/axonn_resource`; in the package (P): `secrets.ex`, `advisory_lock.ex`, `host.ex`, `json.ex`, `poll.ex`, `slug.ex`, `challenge_token.ex`, `platform_config.ex`, `platform_supervisor.ex`, `mailer/`, `passkeys/`, `product/` | none |

Layers (ADR 0008): a directory may name the layers below it, never above.
L3 products and shell: `design/`, `build/`, `studio/`, `release/`, `axonn_web`, `axonn_admin`.
L2 framework: `engine/` and `tracing/` (`packages/axonn_engine`), `model_access/` (`packages/axonn_model_access`). L1 platform services: the
rest. `ops/contexts.exs` assigns every directory its layer and lists the modules
other contexts may name (`platform/FR-003`, the `context_exports` precommit step);
Ash domains and their resources are exported unlisted, and
`ops/baselines/context_exports.tsv` caps each list (`platform/FR-030`, `FR-031`).
No L1 directory names an L2 or L3 module (`platform/FR-001`). The engine names no
product: the `domain_graph` step holds `{"Engine", product}` at 0. (check: domain_graph)

Ranks (`platform/FR-012`): each L1 directory has a `rank:` in `ops/contexts.exs`
and names only L1 directories of lower rank, never one of equal rank. (check: domain_graph)

Rank 0 `repo`, `mailer`; 1 `tenancy/`; 2 `passkeys/`, `storage/`; 3 `accounts/`; 4 `operators/`, `metering/`; 5 `billing/`; 6 `routing/`, `assets/`; 7 `hosting/`; 8 top-level `*.ex` (`Axonn`).

A lower context offers an extension point and a higher one fills it from
`config/config.exs`: a tenant's lifecycle (`Axonn.Tenancy.Lifecycle`), Routing's view of environments
(`Axonn.Routing.Targets`, implemented by `Axonn.Hosting.RoutingTargets`), and
the destinations of upward `belongs_to`s (`environment_resource:`,
`project_resource:`, `member_resource:`). `Gatehouse.Graph.Contexts.upward/2` reports
an upward edge; the baseline test fails on one outside its allowance.

Mix tasks: operator tasks (seeds, db roles, operators) are in `lib/mix/tasks/`; process tasks (`openspec.*`, `mutants.*`, `verify.change`, `axonn.run.trace`, `axonn.run.timeline`, diff scoping for `precommit`) in `dev/mix_tasks/`; test infrastructure (`axonn.test.container`, `axonn.test.db`) in `test/mix_tasks/`.

## `apps/axonn_web` — the studio (`AxonnWeb.*`)

| Path | What lives there |
|---|---|
| `router.ex`, `endpoint.ex` | The main origin. `gallery_*`, `frame_*` and `internal_router.ex` are separate endpoints and routers for preview isolation and internal calls; the internal endpoint is the kit's |
| `live/studio_live.ex` | The single studio LiveView: the rail and its arrangements |
| `live/studio/*_pane.ex` | Socket state per region (`canvas_pane`, `transcript_pane`, `run_pane`, …); events are handled here |
| `components/studio/` | Function components and pure presenters for those regions; they never reference `AxonnWeb.Live.*` |
| `vocabulary_messages.ex`, `declaration_messages.ex` | The msgids of the kit's vocabulary and declaration labels, so `gettext.extract` keeps them |
| `api/` | The v1 HTTP API at `/api/v1` (`api`): AshJsonApi routes and the OpenAPI document (`router.ex`, `open_api.ex`, `actions.ex`), the bearer, request bound and `Idempotency-Key` plugs, JSON:API errors (`errors.ex`, `refusal.ex`, `body_parser.ex`), the run event stream and gate answers (`run_events_controller.ex`, `gate_answer_controller.ex`). Baseline: `priv/api/v1/open_api.json` |
| `live/home_live.ex` | The front door and sign-in |
| `assets/` | JS. Hooks are colocated with their components |
| `dev/` | Probe LiveViews for browser tests, plus `design.lint`, `lint.comments`, `docs.refs`, `docs.links` |

## `apps/axonn_admin` — Axonn's operator console (`AxonnAdminWeb.*`)

Axonn's mount of the admin kit (`endpoint.ex`) and its pages under `product/`.
It may not depend on `axonn_web`. Capability: `admin-console`.

## Outside `apps/`

| Path | What |
|---|---|
| `packages/axonn_platform/` | The L1 platform services (`platform/FR-008`..`FR-010`): the (P) rows above, `Axonn.Platform.Config` (repo, PubSub, task supervisor, Oban) and `Axonn.Platform.Supervisor`, which `Axonn.Application` starts; `priv/billing`, `priv/passkeys`; `dev/standalone/` (stand-in project resource); `test/` (database-free; database-backed tests stay in `apps/axonn/test/axonn`). Depends on `axonn_resource` and `axonn_payments` only |
| `packages/axonn_model_access/` | Model access (`model-access/FR-043`): credentials, the agent CLI (`cli/`), `engine_harness.ex`, `images/`, `consumption.ex`, `config.ex`, `supervisor.ex`. `test/`: database-free |
| `packages/axonn_engine/` | The run engine, product-agnostic (`agents/FR-391`, `agents/FR-450`). `lib/axonn/engine/`: threads, `Run` and its stages, leases, gates and pause, the pipeline reader (`pipeline*.ex`, `registry.ex`), the role runtime and model harness (`roles/`, `harness/`), the AgentRuns port (`port/`), Oban workers, and what a product writes against: the pipeline DSL (`pipeline/dsl.ex`), the seam behaviours (`lifecycle.ex`, `observer.ex` …), `check.ex`, `tool.ex`, `declaration.ex`. `lib/axonn/tracing*`. `dev/fakes/`: the port fakes. `lib/axonn/test_kit/` (test only): the test kit, `conformance/`, `examples*` and the generated-app harness (`generated_app*`); `test/support/fixtures/`: the standalone registry. Names no `apps/` module |
| `packages/axonn_resource/lib/axonn/verification/`, `resource/verification/` | The check runtime (`Axonn.Verification.Runtime`, `Violated`, `Recorder`) and the `verification` section that attaches `ensures` to actions |
| `packages/axonn_resource/lib/axonn/resource/effects*` | The `effects` section, the outbox port, `Testing` (`run_effects/0`, `assert_effect/2`) and `mix effects.check` with its allowance `ops/baselines/effects_check.tsv` |
| `packages/axonn_resource/lib/axonn/domain.ex` | L1 domain macro (FR-086) |
| `packages/axonn_gen/` | The tenant SDK's generator (`AxonnGen`): `mix axonn_gen.new`, the `axonn_gen.gen.<id>` item generators (`lib/axonn_gen/items/<id>/item.yaml`), the plan builders, `mix axonn_gen.upgrade`; Build and Design call it, tenant apps take it as a dev and test dependency |
| `packages/axonn_app/` | The tenant SDK's runtime (`platform/FR-014`): the database extensions, the probe and the wiring check; no Igniter |
| `packages/axonn_ai/`, `packages/axonn_payments/` | The tenant SDK's runtime packages, installed as catalog items from their `priv/items/`; no installable package depends on Axonn (`platform/FR-011`) |
| `packages/axonn_test_kit_web/` | The web test kits (`testing/FR-036`): `AxonnWeb.Journey`, `AxonnWeb.Surface.Test`, `Axonn.Examples.Routes`; options in `config :axonn_test_kit_web` |
| `packages/axonn_admin_kit/` | The operator console a product mounts (`AxonnAdminKit.Endpoint`): platform pages, operator auth, the `ProductAdmin` DSL |
| `packages/axonn_observability/` | Telemetry derived from declarations (`observability/FR-001`..`FR-009`): names, the event catalog, `metrics/0`, rollups, alert rules and objectives, the Ash tracer, the health sweep, queue depth, step cost, funnel events; the emit primitives and the `observability` section are in `packages/axonn_resource`. `test/`: the domain, span, objectives and rollup tests over the platform's test repo; the tests that need product fixtures stay in `apps/axonn/test/axonn/observability` |
| `packages/axonn_web_kit/` | The web framework (`AxonnWeb.*` base and `AxonnWebKit.*`): `axonn_web.ex`, the studio shell `lib/axonn_web/shell/` (`studio/FR-401`; UI kit in `shell/ui/`, names no product module), sign-in and passkeys (`auth/`, `auth_controller.ex`, `live/passkeys_live.ex`), organization and invitation controllers, `plugs/`, live hooks, `interaction.ex` (interaction tiers), layouts, the internal endpoint, `gettext.ex` (reads `apps/axonn_web/priv/gettext`); downloads, security headers, origins, live revocation, passkey JS. `~p` paths verify against the router `config :axonn_web, AxonnWeb, router:` names (`AxonnWebKit.Routes`) |
| `openspec/specs/<capability>/` | How the system behaves today |
| `openspec/changes/` | Work in flight; `archive/` is frozen history, hidden from `rg`/`Grep` by `.ignore` (`rg --no-ignore-dot` reaches it; `archive/INDEX.tsv` maps an id to its change; `git grep … ':!openspec/changes/archive'`) |
| `packages/axonn_host/` | A product's production host (`deployment/FR-083`): `priv/ansible/roles` (the neutral roles) and `priv/ansible/molecule`, `priv/bin` (`release.sh`, `bootstrap.sh`, `pg-upgrade.sh`), `AxonnHost` reading `ops/host.exs`, and the operator entry point, `mix host.*` (`converge`, `rehearse`, `status`, `logs`, `deploy`, `rollback`, `probe`, `pg_upgrade`, `graders`). This product's own roles stay in `ops/ansible/roles` |
| `ops/scripts/` | The git merge driver `bookkeeping_merge.exs`, `shellcheck.sh`, `ansible-lint.sh` |
| `ops/` | `axonn_ops`: Axonn's gates (`Ops.Gates`), planner, source rules and graph sources; the `mix ops.*` tasks (`ops.domain_graph`, `ops.context_exports`, `ops.layers`, `ops.reference_layers`, `ops.domain_inventory`) |
| `packages/gatehouse/`, `packages/gatehouse_openspec/` | The dev tooling the root aliases call (gates, tests, mutation, `Gatehouse.Graph`) and its OpenSpec checks; configured by `.gatehouse.exs` |
| `.loop/` | What the pawl runner reads |
