# Codemap

Where things live, so you can open the right file before you search. Capability
names: [`conventions.md`](conventions.md), "Naming". Every package is its own
Mix project; the root `mix.exs` is a workspace that path-depends on all of them
and on `ops`, and runs the gates.

## `packages/` — the framework

| Package | What lives there | Capability |
|---|---|---|
| `lagrange_resource` | The resource base (`Lagrange.Resource`), the tenant scope, the L1 domain macro (`domain.ex`), the check runtime (`verification/`, `resource/verification/`), the `effects` section and its outbox port, the emit primitives and the `observability` section | `platform`, `verification` |
| `lagrange_platform` | The L1 platform services (`platform/FR-008`..`FR-010`) under `lib/lagrange/`: `accounts/`, `tenancy/`, `operators/`, `billing/`, `metering/`, `assets/`, `storage/` (the only module that runs `git`), `effects/`, `webhooks/`, `http/`, `passkeys/`, `mailer/`, `product/`; `Lagrange.Platform.Config` and `Lagrange.Platform.Supervisor`, which a product starts | `accounts`, `tenancy`, `operators`, `billing`, `metering`, `assets`, `webhooks`, `platform` |
| `lagrange_model_access` | Model access (`model-access/FR-043`): credentials, the agent CLI (`cli/`), `engine_harness.ex`, `images/`, `consumption.ex` | `model-access` |
| `lagrange_engine` | The run engine, product-agnostic (`engine/FR-391`, `engine/FR-450`): threads, `Run` and its stages, leases, gates and pause, the pipeline DSL and reader, the role runtime, the AgentRuns port, Oban workers, the seam behaviours, `check.ex`, `tool.ex`; tracing; `dev/fakes/` (port fakes); the engine test kit and the generated-app harness | `engine` |
| `lagrange_observability` | Telemetry derived from declarations (`observability/FR-001`..`FR-009`): names, the event catalog, metrics, rollups, alert rules and objectives, the Ash tracer, the health sweep | `observability` |
| `lagrange_web_kit` | The web framework (`LagrangeWeb.*`, `LagrangeWebKit.*`): the shell (`lib/lagrange_web/shell/`, `web-shell/FR-401`), sign-in and passkeys, plugs, live hooks, interaction tiers, layouts, the internal endpoint, its own `priv/gettext` | `web-shell` |
| `lagrange_admin_kit` | The operator console a product mounts (`LagrangeAdminKit.Endpoint`): platform pages, operator auth, the `ProductAdmin` DSL | `admin-console` |
| `lagrange_gen` | The tenant SDK's generator: `mix lagrange_gen.new`, the `lagrange_gen.gen.<id>` item generators (`lib/lagrange_gen/items/<id>/item.yaml`), the plan builders, `mix lagrange_gen.upgrade` | `platform` |
| `lagrange_app`, `lagrange_ai`, `lagrange_payments` | The tenant SDK's runtime packages (`platform/FR-014`), installed as catalog items from their `priv/items/` | `platform`, `billing` |
| `lagrange_test_kit`, `lagrange_test_kit_web` | The test kits for an application on `lagrange_app` and for its web layer (`testing/FR-036`) | `testing` |
| `lagrange_host` | A product's production host (`deployment/FR-083`): the neutral Ansible roles and Molecule scenarios, `priv/bin`, `mix host.*` | `deployment` |
| `lagrange_browser`, `lagrange_site`, `lagrange_fonts`, `lagrange_media`, `lagrange_canvas` | Sandboxed Chromium; fetching a site under a destination policy; fonts and their licences; media generation providers; the design document fold | none |
| `gatehouse`, `gatehouse_openspec` | The dev tooling the root aliases call (gates, test lanes, mutation, `Gatehouse.Graph`) and its OpenSpec checks; configured by `.gatehouse.exs`. The process defaults ship in `gatehouse_openspec/priv/openspec` | `verification`, `testing` |

Layers (ADR 0008): a package may name the layers below it, never above.
L2 framework: `lagrange_engine` (with tracing) and `lagrange_model_access`.
L1 platform services: `lagrange_platform` and `lagrange_resource`.
`ops/contexts.exs` assigns every directory its layer and rank; no L1
directory names an L2 module (`platform/FR-001`). (check: ops/test/promoted/make_the_platform_name_nothing_above/platform_names_nothing_above_test.exs)

Ranks (`platform/FR-012`): each L1 directory has a `rank:` in `ops/contexts.exs`
and names only L1 directories of lower rank. (check: ops/test/promoted/rank_the_platform_contexts/ranks_test.exs)

## Outside `packages/`

| Path | What |
|---|---|
| `openspec/specs/<capability>/` | How the framework behaves today |
| `openspec/changes/` | Work in flight; `archive/` is frozen history (`archive/INDEX.tsv` maps an id to its change) |
| `openspec/adr/` | The framework's architecture decisions |
| `lib/` | `Lagrange.Workspace.Repo`, the repo the root's `ash_codegen` checks each package's snapshots and migrations against |
| `ops/` | `lagrange_ops`: the gates (`Ops.Gates`), the diff planner (`Ops.DiffScope`), source rules, test lanes and tiers (`ops/tiers.exs`), graph sources and the `mix ops.*` tasks |
| `ops/baselines/` | Measured rows the gates hold: unlinked scenarios, spec refs, the domain graph, boundary exemptions |
| `ops/scripts/` | The git merge driver `bookkeeping_merge.exs`, `shellcheck.sh`, `ansible-lint.sh` |
| `ci/gate.gitlab-ci.yml` | The GitLab gate jobs this repository and a product's pipeline extend |
