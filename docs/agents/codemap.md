# Codemap

Where things live, so you can open the right file before you search. Capability
names come from the table in [`conventions.md`](conventions.md), "Naming"; the
domain list is `ash_domains` in `config/config.exs`.

## `apps/axonn` — the platform (`Axonn.*`)

Each domain is `lib/axonn/<dir>/<dir>.ex` (or `lib/axonn/<dir>.ex`); resources sit
beside it, with `changes/`, `checks/`, `validations/` and `workers/` subdirectories.

| Dir | Files | What lives there | Capability |
|---|---|---|---|
| `design/` | 234 | Design runs: lanes and variants (`variant.ex`, `lanes/`), the design CLI port (`port/cli.ex`, `port/fake.ex`), site capture (`capture/`, `template_capture.ex`), references and Refero (`reference/`, `refero/`), templates (`template/`, `template_page/`, `templates/`), the item catalog and its operator listings (`catalog.ex`, `items.ex`, `item_listing.ex`), materializing a design into code (`materializer/`, `materialization.ex`), rendering (`render/`), skills (`skills/`) | `design`, `design-*` |
| `agents/` | 130 | Threads, `AgentRun` and its stages, leases, gates and pause (`agent_run.ex`, `pipeline/`, `gates.ex`, `pause.ex`), the role prompts (`roles/`), briefing, the AgentRuns port (`port/`), Oban workers | `agents`, `agents-*` |
| `sandbox/` | 75 | Projects and their sandboxes: provisioning, BEAM sandboxes (`beam/`), publishing (`publish/`), the data store, network grants, the status watcher | `sandbox` |
| `accounts/` | 65 | Users, auth, invitations, memberships, organizations, notifications | `accounts` |
| `routing/` | 36 | Hostnames → environments, domain verification, certificate authorization | `routing` |
| `tenancy/` | 26 | Tenant identity and isolation | `tenancy` |
| `operators/` | 25 | Platform staff who use the admin app | `operators` |
| `model_access/` | 21 | Credentials, and launching and confining the agent CLI (`cli/launch.ex`, argv in `cli/args.ex`, env in `cli/env.ex`, stream parsing in `cli/events.ex`) | `model-access` |
| `billing/` | 16 | Plans, subscriptions and provider events (Stripe and a fake) | `billing` |
| `storage/` | 12 | The only module that runs `git` (`repository.ex`), workspaces, object storage, content sniffing (`content.ex`) | none |
| `assets/` | 9 | Project assets and tags | `assets` |
| `metering/` | 9 | Consumption records and bounds | `metering` |
| `studio/` + `studio.ex` | 40 | The composition module `axonn_web` calls. It owns no resource: conversations, the design flow, environments, template editing | `studio-*` |
| `workers/` | 4 | Cross-tenant Oban plumbing (`fair_engine.ex`) | none |
| top-level `*.ex` | — | `scope.ex` (tenant context), `release.ex` (release entry points), `repo.ex`, `secrets.ex`, `tracing.ex`, `resource.ex` (a Spark extension), `advisory_lock.ex` | none |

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
| `components/ui/` | The vendored UI kit (`action_button`, `dialog`, …) |
| `components/core_components.ex`, `layouts/` | Phoenix base components and layouts |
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
| `openspec/specs/<capability>/` | How the system behaves today |
| `openspec/changes/` | Work in flight; `archive/` is frozen history, rarely worth reading |
| `ops/scripts/` | `run_timeline.exs` (one run's timeline), `domain_inventory.exs`, `domain_graph.exs`, and the frozen-corpus checks |
| `.loop/` | What the pawl runner reads from this repo |
| `docs/legacy/` | The frozen Spec Kit corpus. Never edit it |
