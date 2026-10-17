# Codemap

Where things live, so you can open the right file before you search. Capability
names come from the table in [`conventions.md`](conventions.md), "Naming"; the
domain list is `ash_domains` in `config/config.exs`.

## `apps/axonn` and `packages/axonn_platform` — the platform (`Axonn.*`)

Each domain is `lib/axonn/<dir>/<dir>.ex` (or `lib/axonn/<dir>.ex`); resources sit
beside it, with `changes/`, `checks/`, `validations/` and `workers/` subdirectories.
Rows marked (P) are in `packages/axonn_platform/lib/axonn`; the rest are in
`apps/axonn/lib/axonn`.

| Dir | Files | What lives there | Capability |
|---|---|---|---|
| `design/` | 234 | Design runs: lanes and variants (`variant.ex`, `lanes/`), the design CLI port (`port/cli.ex`, `port/fake.ex`), site capture (`capture/`, `template_capture.ex`), references and Refero (`reference/`, `refero/`), templates (`template/`, `template_page/`, `templates/`), the item catalog and its operator listings (`catalog.ex`, `items.ex`, `item_listing.ex`), materializing a design into code (`materializer/`, `materialization.ex`), rendering (`render/`), skills (`skills/`) | `design`, `design-*` |
| `engine/` | — | Not here: the run engine is `packages/axonn_engine` (see "Outside `apps/`"); the app configures it under `:axonn_engine` and starts `Axonn.Engine.Supervisor` | `agents`, `agents-*` |
| `build/` | 28 | The build product: its pipeline declaration (`pipeline.ex`), the planner, coder and verifier roles (`roles/`), the run plan (`run_plan.ex`, `run_plan/`), briefing, proof, the fullstack handoff, and the seam modules the engine calls (`lifecycle.ex`, `prompts.ex`, `profiles.ex`, `observer.ex`, `restore.ex`) | `agents-*` |
| `hosting/` | 73 | Projects and their sandboxes (`Axonn.Hosting`): provisioning, BEAM sandboxes (`beam/`), publishing (`publish/`, proving through the `publish/prover.ex` port), the sandbox actor (`actor.ex`), generated-app credentials (`credentials.ex`), schema and migrations (`schema.ex`), the compile and route probes (`probe.ex`), the data store, network grants, the status watcher | `sandbox` |
| `accounts/` (P) | 64 | Users, auth, invitations, memberships, organizations, notifications | `accounts` |
| `routing/` | 35 | Hostnames → environments, domain verification, certificate authorization | `routing` |
| `tenancy/` (P) | 30 | Tenant identity and isolation, and cross-tenant Oban plumbing (`fair_engine.ex`, `workers/`) | `tenancy` |
| `operators/` (P) | 25 | Platform staff who use the admin app | `operators` |
| `model_access/` | — | Not here: model access is `packages/axonn_model_access` (see "Outside `apps/`"); the app configures it under `:axonn_model_access` and starts `Axonn.ModelAccess.Supervisor` | `model-access` |
| `billing/` (P) | 16 | Plans, subscriptions and provider events (Stripe and a fake) | `billing` |
| `storage/` (P) | 12 | The only module that runs `git` (`repository.ex`), workspaces, object storage, content sniffing (`content.ex`) | none |
| `verification/` (P) | 3 | Recorded check violations (`Axonn.Verification.Violation`) and the platform recorder | `verification` |
| `effects/` + `effects.ex` (P) | 6 | The transactional outbox of declared side effects (`platform/FR-021`): `Run` rows, their `RunEffect` job and the attempt, retention (`Run`'s scheduled `:prune`); the `effects` section itself is in `packages/axonn_resource` | `platform` |
| `observability/` | 10 | Telemetry derived from declarations (`observability/FR-001`..`FR-009`): names and the event catalog, `metrics/0`, alert rules, the Ash tracer, the health sweep and funnel events; the emit primitives and the `observability` section are in `packages/axonn_resource` (`span.ex`, `objectives.ex`) | `observability` |
| `webhooks/` + `webhooks.ex` (P) | 15 | Signed outbound webhooks and verified inbound ones (`webhooks/FR-001`..`FR-004`): endpoints, deliveries and their `:deliver_webhook` effect, signing (`signature.ex`), inbound sources and receipts (`inbound.ex`, `inbound_receipt.ex`); the engine's outward events are `engine/event_catalogue.ex` | `webhooks` |
| `http/` + `http.ex` (P) | 2 | The capped HTTP client (`Axonn.Http`) and where an outbound request may go (`http/destination.ex`, `Axonn.Http.Destination`) | none |
| `assets/` (P) | 9 | Project assets and tags | `assets` |
| `metering/` (P) | 9 | The consumption ledger and bounds; delegated and image consumption is recorded by `model_access/consumption.ex` | `metering` |
| `studio/` + `studio.ex` | 40 | The composition module `axonn_web` calls. It owns no resource: conversations, the design flow, environments, template editing | `studio-*` |
| top-level `*.ex` | — | `application.ex`, `release.ex` (release entry points), `repo.ex`; `scope.ex` and `resource.ex` are in `packages/axonn_resource`; in the package (P): `secrets.ex`, `advisory_lock.ex`, `host.ex`, `json.ex`, `poll.ex`, `slug.ex`, `challenge_token.ex`, `platform_config.ex` (`Axonn.Platform.Config`), `platform_supervisor.ex` (`Axonn.Platform.Supervisor`), and `mailer/`, `passkeys/`, `product/` | none |

Layers (ADR 0008): a directory may name the layers below it, never above.
L3 products and shell: `design/`, `build/`, `studio/`, `release/`, `axonn_web`, `axonn_admin`.
L2 framework: `engine/` and `tracing/` (both in `packages/axonn_engine`), `model_access/` (`packages/axonn_model_access`). L1 platform services: the
rest. `ops/contexts.exs` is the list. No L1 directory names an L2 or L3 module
(`platform/FR-001`). `ops/contexts.exs` assigns every directory its layer and
lists the modules other contexts may name (`platform/FR-003`,
`apps/axonn/test/context_exports_test.exs`); Ash domains and their resources
are exported without being listed, and `ops/baselines/context_exports.tsv`
caps each context's list (`platform/FR-030`, `platform/FR-031`). The engine names no product:
`apps/axonn/test/domain_graph_baseline_test.exs` holds `{"Engine", product}` at 0. (check: apps/axonn/test/domain_graph_baseline_test.exs)

Ranks (`platform/FR-012`): each L1 directory has a `rank:` in `ops/contexts.exs`
and names only L1 directories of lower rank, never one of equal rank. (check: apps/axonn/test/domain_graph_baseline_test.exs)

| Rank | Directories |
|---|---|
| 0 | `repo`, `mailer` |
| 1 | `tenancy/` |
| 2 | `passkeys/`, `storage/` |
| 3 | `accounts/` |
| 4 | `operators/`, `metering/` |
| 5 | `billing/` |
| 6 | `routing/`, `assets/` |
| 7 | `hosting/` |
| 8 | top-level `*.ex` (`Axonn`) |

A lower context offers an extension point and a higher one fills it from
`config/config.exs`: a tenant's lifecycle (`Axonn.Tenancy.Lifecycle`,
participants per context), Routing's view of environments
(`Axonn.Routing.Targets`, implemented by `Axonn.Hosting.RoutingTargets`), and
the destinations of `belongs_to`s that point up (`environment_resource:`,
`project_resource:`, `member_resource:`). `Ops.DomainGraph.upward/2` reports
an upward edge and the baseline test fails on one outside its allowance.

Mix tasks: operator tasks are in `lib/mix/tasks/` (seeds, db roles, operators). Process
tasks are in `dev/mix_tasks/` (`openspec.*`, `mutants.*`, `verify.change`, `axonn.run.trace`,
diff scoping for `precommit`). Test infrastructure tasks are in `test/mix_tasks/`
(`axonn.test.container`, `axonn.test.db`).

## `apps/axonn_web` — the studio (`AxonnWeb.*`)

| Path | What lives there |
|---|---|
| `router.ex`, `endpoint.ex` | The main origin. `gallery_*`, `frame_*` and `internal_*` are separate endpoints and routers for preview isolation and internal calls |
| `live/studio_live.ex` | The single studio LiveView: the rail and its arrangements |
| `live/studio/*_pane.ex` | Socket state per region (`canvas_pane`, `transcript_pane`, `run_pane`, `element_pane`, …). Events are handled here |
| `components/studio/` | Function components and pure presenters for those regions. They never reference `AxonnWeb.Live.*`, and `boundary` enforces that |
| `shell/` | The studio shell (`AxonnWeb.Shell.*`, `studio/FR-401`): the UI kit in `shell/ui/`, core components, type and tiers, and the product-neutral studio parts. It names no product module |
| `components/layouts/` | Axonn's layouts |
| `api/` | The v1 HTTP API at `/api/v1` (`api`): AshJsonApi routes and the OpenAPI document (`router.ex`, `open_api.ex`, `actions.ex`), the bearer token, request bound and `Idempotency-Key` plugs (`bearer.ex`, `rate_limit.ex`, `idempotency.ex`), JSON:API errors (`errors.ex`, `refusal.ex`, `body_parser.ex`), the run event stream and gate answers (`run_events_controller.ex`, `gate_answer_controller.ex`). The committed v1 baseline is `priv/api/v1/open_api.json` |
| `live/home_live.ex` | The front door and sign-in |
| `interaction.ex` | Every studio interaction and its responsiveness tier |
| `assets/` | JS. Hooks are colocated with their components |
| `dev/` | Probe LiveViews mounted for browser tests, plus `design.lint`, `lint.comments`, `docs.refs` and `docs.links` |

## `apps/axonn_admin` — the operator console (`AxonnAdminWeb.*`)

There is one LiveView per resource under `live/` (tenants, users, runs, templates,
captures, plans, audit, …). It may not depend on `axonn_web` (see `mix.exs`),
and it has its own daisyUI components. Capability: `admin-console`.

## Outside `apps/`

| Path | What |
|---|---|
| `packages/axonn_platform/` | The L1 platform services (`platform/FR-008`..`FR-010`): the (P) rows above, `Axonn.Platform.Config` (repo, PubSub, task supervisor, Oban) and `Axonn.Platform.Supervisor`, which `Axonn.Application` starts. `priv/billing` and `priv/passkeys`. `dev/standalone/`: the stand-in project resource for a build alone. `test/`: the database-free platform tests; database-backed ones stay in `apps/axonn/test/axonn`. Depends on `axonn_resource` and `axonn_payments` only |
| `packages/axonn_model_access/` | Model access (`model-access/FR-043`, `FR-044`). `lib/axonn/model_access/`: credentials, launching and confining the agent CLI (`cli/launch.ex`, argv in `cli/args.ex`, env in `cli/env.ex`, stream parsing in `cli/events.ex`), the engine's harness (`engine_harness.ex`), images (`images/`), `consumption.ex` (delegated and image consumption, recorded through `Metering`), `config.ex` (`Axonn.ModelAccess.Config`) and `supervisor.ex`. `test/`: the database-free tests; database-backed and delegated-CLI ones stay in `apps/axonn/test/axonn/model_access`. Depends on `axonn_engine`, `axonn_platform` and `axonn_resource` |
| `packages/axonn_engine/` | The run engine, product-agnostic (`agents/FR-391`, `agents/FR-450`). `lib/axonn/engine/`: threads, `Run` and its stages, leases, gates and pause (`run.ex`, `gates.ex`, `pause.ex`), the pipeline reader (`pipeline.ex`, `pipelines.ex`, `registry.ex`), the role runtime and model harness (`roles/`, `harness/`), the AgentRuns port (`port/`), Oban workers, `config.ex` and `supervisor.ex`, and what a product writes against: the pipeline DSL (`pipeline/dsl.ex`), the seam behaviours (`lifecycle.ex`, `restorable.ex`, `prompt_source.ex`, `profile_source.ex`, `observer.ex`), `check.ex`, `tool.ex`, `declaration.ex`. `lib/axonn/tracing*`: Tracing. `dev/fakes/`: the port fakes. `test/support/kit/`: the test kit and port conformance suites; `test/support/fixtures/`: the standalone registry. Names no `apps/` module |
| `packages/axonn_resource/lib/axonn/verification/`, `resource/verification/` | The check runtime (`Axonn.Verification.Runtime`, `Violated`, `Recorder`) and the `verification` section that attaches `ensures` to actions (`Axonn.Resource.Verification`) |
| `packages/axonn_resource/lib/axonn/resource/effects*` | The `effects` section (`Axonn.Resource.Effects`), the outbox port, `Testing` (`run_effects/0`, `assert_effect/2`) and `mix effects.check` with its allowance `ops/baselines/effects_check.tsv` |
| `sdk/axonn_gen/` | The tenant SDK's generator (`AxonnGen`): `mix axonn_gen.new`, the `axonn_gen.gen.<id>` item generators and their `lib/axonn_gen/items/<id>/item.yaml`, the plan builders, `mix axonn_gen.upgrade`; Build and Design call it, tenant apps take it as a dev and test dependency |
| `sdk/axonn_app/` | The tenant SDK's runtime (`AxonnApp`, `platform/FR-014`): the database extensions, the probe and the wiring check that generated code names; no Igniter |
| `sdk/axonn_ai/`, `sdk/axonn_payments/` | The tenant SDK's runtime packages (`AxonnAi`, `AxonnPayments`), installed as catalog items from their `priv/items/`; no `sdk/` package depends on Axonn (`platform/FR-011`) |
| `apps/axonn/dev/test_kit/examples*` | The examples kit, test only: `Axonn.Examples` companions (`*_examples_test.exs`), the runner, built state, path verifier, coverage and report formatter, the `lint.examples` and `lint.tautology` lints (`dev/test_kit/mix_tasks`) and the overlap registry (`apps/axonn/overlap.baseline`) |
| `openspec/specs/<capability>/` | How the system behaves today |
| `openspec/changes/` | Work in flight; `archive/` is frozen history, rarely worth reading |
| `ops/scripts/` | `run_timeline.exs` (one run's timeline), `domain_inventory.exs`, `domain_graph.exs`, `context_exports.exs`, and the frozen-corpus checks |
| `ops/lib/mutation/` | `mix mutate` (`Ops.Mutation`): scope, operators, runner, records, report; loaded by the root alias, compiled into no app |
| `.loop/` | What the pawl runner reads from this repo |
| `docs/legacy/` | The frozen Spec Kit corpus. Never edit it |
