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
modules from `lib`, Reelsberry names one module
(`LagrangeWeb.Shell.CapabilityTier`, as a telemetry module in its
`config/config.exs:54`), and RESHER's move plan names `lagrange_engine`
for the flow runtime only (RESHER
`openspec/changes/151-move-onto-lagrange-platform/`). RESHER, an ERP with
AI off, would compile about 66k lines of engine and billing that do
nothing for it. Principle XIII ("second consumer", "deep, not wide",
`packages/gatehouse_openspec/priv/openspec/principles.md:317-360`) says
single-consumer code does not belong on the core path.

The owner set a stronger target on 2026-11-05: product-only code leaves
the Lagrange repository. Code with exactly one consumer and no planned
second becomes a package inside that product's repository, as a path
dependency; it becomes a separately published package, with its own
repository and versions, only when a second product consumes it. The
agent engine is not such code: agents will run in Reelsberry and RESHER
too, so it stays a Lagrange package a product opts into. Lagrange keeps
no Russian text: product language goes with the code that leaves. The
owner permitted the move into Axonn's repository on 2026-11-05.

## What Changes

- **The web kit sheds the studio.** `lagrange_web_kit` keeps sign-in,
  organizations, the shell's router and core components,
  `LagrangeWeb.Screen`, plugs, live hooks and every module a second
  product names, and depends at runtime on `lagrange_resource`,
  `lagrange_kernel` and `live_optimistic` only.
- **The billing and asset controllers compile only when their package
  is present.** `lagrange_billing` and `lagrange_storage` become optional
  dependencies of the web kit.
- **Axonn's chat studio leaves the Lagrange repository for Axonn's,** by
  the placement table in design.md: the parts of `LagrangeWeb.Shell` that
  name the engine (composer, transcript, rail, plan, wording, run feed and
  the rest), their journeys in `lagrange_test_kit_web` and the `studio`
  translations only they use. In Axonn they form a package Axonn's
  repository holds as a path dependency. **BREAKING** for Axonn, with one
  upgrader step that rewrites each moved name. The owner permitted this
  move on 2026-11-05.
- **The agent admin pages become an optional Lagrange package,
  `lagrange_engine_admin`.** The admin kit's agent pages and the live
  agent feed `LagrangeAdminWeb.AtlasLive.Feed` move there under
  `LagrangeEngineAdmin.*`; it depends on the admin kit and the engine and
  registers its pages through the admin kit's page declaration. A product
  that runs agents lists it; the admin kit loses its engine edge.
- **The engine stays an optional Lagrange package,** compiled only into
  a product that lists it. Its shipped prompts keep no Russian text: the
  Russian examples in `prompt/shipped/reader.progress.md` become
  translation data by `ship-russian-translations-as-a-locale-package`
  (D6a).
- **`lagrange_hosting` stays an optional Lagrange package for now,** with
  a recorded decision point (D7): it leaves for Axonn's repository if no
  second product lists it by 2027-02-05.
- **The living requirements of the leaving code leave with it,** as
  REMOVED deltas in this change; Axonn's repository takes them into its
  own specs at the move.

## Non-Goals

- Moving any part of the engine out of Lagrange. Axonn, Reelsberry and
  the loop use its flow runtime, RESHER plans to, and agents will run in
  Reelsberry and RESHER. `split-the-flow-runtime-from-agent-words`
  splits its words inside the engine.
- A published studio package. The chat studio has one consumer; it
  becomes published only when a second product consumes it.
- The framework's own Russian translations (`default.po`, `errors.po`,
  `vocabulary.po`, and `studio` messages a staying module uses). The
  draft `ship-russian-translations-as-a-locale-package` (another lane)
  moves them into each product (its SCR-001); this change moves only the language
  of the code that leaves.
- Renaming `LagrangeWeb` or `lagrange_web_kit`.

## Metric

- `lib` lines in the runtime closure of a product that lists only
  `lagrange_web_kit`: 143,722 today; target 60,000 or fewer.
- Lagrange packages depending on `lagrange_engine` at runtime: 6 today
  (admin_kit, hosting, model_access, observability, test_kit_web,
  web_kit); target 4 (hosting, model_access, observability,
  engine_admin), none of them on a product's path unless it lists them.
- Lines of Lagrange `lib` code with exactly one consumer and no planned
  second, by the placement table: counted by task 1.2; target 0 after the
  move, except `lagrange_hosting` until its decision point.
- Compile time of a fresh web_kit-only fixture product, before and after,
  recorded as `MEASURED` in `docs/agents/measurements.md`.

## Capabilities

### New Capabilities

None. The chat studio leaves the framework, so the framework specifies
no studio capability.

### Modified Capabilities

- `platform`: adds `platform/FR-142` and `platform/FR-143`.
- `admin-console`: adds `admin-console/FR-063`, the agent pages as an
  optional package.
- `web-shell` and any other capability whose holding tests all leave
  with the chat studio: REMOVED deltas, listed by task 1.3.

## Impact

- `packages/lagrange_web_kit`: `lib/lagrange_web/shell/**` minus router,
  core components, layout and modules a second product names; the
  `studio` messages only moved modules use; `mix.exs` deps.
- `packages/lagrange_admin_kit`: agent pages and `atlas_live/` (with
  `AtlasLive.Feed`) leave `live/` for the new
  `packages/lagrange_engine_admin`.
- `packages/lagrange_engine`: nothing moves.
- `packages/lagrange_test_kit_web`: the engine edge and the chat studio's
  journeys.
- `packages/lagrange_hosting`: unchanged; D7 records its decision point.
- `ops/layers.exs`, `ops/contexts.exs`, `ops/moved.tsv`,
  `docs/agents/codemap.md` (generated).
- `lagrange_ops` (the `ops` folder): the check over `ops/moved.tsv` for
  `platform/FR-143`, in `ops/test/gates/moved_test.exs`.
- `Lagrange.Product.Upgrade`: one step listing the moved names.
- Axonn: a new package in its repository holding the chat studio, about
  55 `LagrangeWeb.Shell.*` names, its agent admin pages renamed to
  `LagrangeEngineAdmin.*` and the `AtlasLive.Feed` child, rewritten by
  the upgrader. Reelsberry: none, since the one module it names stays.
