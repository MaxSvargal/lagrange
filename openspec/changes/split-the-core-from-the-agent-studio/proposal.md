## Why

A product that wants sign-in, organizations and screens compiles the
whole agent studio. `lagrange_web_kit` depends at runtime on the engine,
billing and storage (`packages/lagrange_web_kit/mix.exs:66-69`), and
through billing on payments and host. Its runtime closure is 143,722
`lib` lines (MEASURED 2026-11-05, `mix.exs` closure without test-only and
optional edges): engine 61,190, kernel 31,777, web_kit 26,794, storage
6,752, billing 5,259, resource 5,095, payments 3,996, host 2,732.

The reason is one directory. 20,103 of web_kit's 26,794 `lib` lines are
`LagrangeWeb.Shell`, Axonn's chat studio (composer 39 KB, transcript
41.6 KB, rail 38.9 KB, wording 30.8 KB, plan 19.7 KB), and all 15 web_kit
files that name `Lagrange.Engine` are under
`packages/lagrange_web_kit/lib/lagrange_web/shell/`. The other two edges
are one controller each: `controllers/billing_notification_controller.ex`
and `controllers/asset_controller.ex`. The admin kit carries the same
studio: `agent_profile_live.ex` 33 KB, `prompt_live.ex` 21.7 KB,
`performance_live.ex` 13.1 KB, `model_tier_live.ex`, `image_model_live.ex`,
`replay_live/`, `atlas_live/`, `experiment_live/`, about 6k lines in
`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/`. Six packages
depend on the engine at runtime: admin_kit, hosting, model_access,
observability, test_kit_web and web_kit.

Only Axonn uses the studio: it names up to 55 `LagrangeWeb.Shell.*`
modules from `lib`, Reelsberry names one config key
(`LagrangeWeb.Shell.CapabilityTier`, its `config/config.exs:54`), and
RESHER's move plan names `lagrange_engine` once against `gatehouse` 40
times (RESHER `openspec/changes/151-move-onto-lagrange-platform/`).
RESHER, an ERP with AI off, would compile about 66k lines of engine and
billing that do nothing for it. Principle XIII ("second consumer", "deep,
not wide",
`packages/gatehouse_openspec/priv/openspec/principles.md:317-360`) says
single-consumer code does not belong on the core path.

## What Changes

- **A new package, `lagrange_studio`,** above the core. It holds the chat
  shell (composer, transcript, rail, plan, wording, run feed and the
  rest of `LagrangeWeb.Shell` that names the engine), the admin kit's
  agent pages and the live agent feed `LagrangeAdminWeb.AtlasLive.Feed`
  (a supervision child Axonn starts), under `LagrangeStudio.*`. **BREAKING** for Axonn,
  with an upgrader that rewrites each moved name.
- **`lagrange_web_kit` keeps sign-in, organizations, the shell's router
  and core components, `LagrangeWeb.Screen`, plugs and live hooks,** and
  depends at runtime on `lagrange_resource`, `lagrange_kernel` and
  `live_optimistic` only.
- **The billing and asset controllers compile only when their package
  is present.** `lagrange_billing` and `lagrange_storage` become optional
  dependencies of the web kit.
- **The admin kit's agent pages register through the admin kit's page
  declaration** from `lagrange_studio`, as a product adds a page today.
- **`lagrange_test_kit_web` loses its runtime engine edge;** the studio's
  journeys move with the studio.

## Non-Goals

- Moving the engine's agent words. `split-the-flow-runtime-from-agent-words`
  does that inside the engine.
- Moving the studio back into Axonn. The loop (`run-a-change-through-a-coding-loop`)
  is the studio's planned second consumer, so it stays in the framework
  repo, above the core.
- Splitting `lagrange_hosting`. No other package depends on it, so a
  product that does not list it already compiles none of it.
- Renaming `LagrangeWeb` or `lagrange_web_kit`.

## Metric

- `lib` lines in the runtime closure of a product that lists only
  `lagrange_web_kit`: 143,722 today; target 60,000 or fewer.
- Core packages depending on `lagrange_engine` at runtime: 6 today
  (admin_kit, hosting, model_access, observability, test_kit_web,
  web_kit); target 3 (hosting, model_access, observability), plus
  `lagrange_studio`.
- Compile time of a fresh web_kit-only fixture product, before and after,
  recorded as `MEASURED` in `docs/agents/measurements.md`.

## Capabilities

### New Capabilities

- `studio`: `studio/FR-001`, the studio as one package a product adds or
  leaves out. `generate-a-product-that-boots-from-its-declaration`
  reads this capability to decide whether a generated product carries
  the studio.

### Modified Capabilities

- `platform`: adds `platform/FR-142` and `platform/FR-143`.

## Impact

- `packages/lagrange_web_kit`: `lib/lagrange_web/shell/**` minus router,
  core components and layout; `mix.exs` deps.
- `packages/lagrange_admin_kit`: agent pages and `atlas_live/` (with
  `AtlasLive.Feed`) leave `live/`.
- `packages/lagrange_test_kit_web`: the engine edge and studio journeys.
- New `packages/lagrange_studio`, `ops/layers.exs`, `ops/contexts.exs`,
  `docs/agents/codemap.md` (generated).
- `Lagrange.Product.Upgrade`: one step listing the moved names.
- Axonn: about 55 `LagrangeWeb.Shell.*` names, its agent admin pages
  and the `AtlasLive.Feed` child in its admin application, rewritten by
  the upgrader. Reelsberry: one config key.
