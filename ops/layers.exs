# The layer of every lib file in the umbrella (`platform/FR-024`).
# A path ending in "/" covers its directory; any other path
# covers one file. The longest matching path decides; a file no path covers
# is `:unassigned`.
#
# `capability` holds code two products share; it names the platform and the
# framework, never a product (`platform/FR-045`). `product` is keyed by product
# name; one product naming another is a violation (`platform/FR-044`). `ceiling`
# is the violation count the `layers` gate allows; it only goes down
# (`platform/FR-046`).
#
# `incubating: %{"packages/NAME" => PRODUCT_KEY}` marks a product's generic package (ADR 0013):
# its files are the product's, and it names no module of the product outside it and no internal
# module of another incubating package (`platform/FR-255`). A row needs a `mix.exs` and a `test`
# directory.
#
# A package's role is the layer that names its directory (`platform/FR-011`).
# `tenant_runtime` and `platform_client` sit below `framework` and above
# `library`; a tenant application installs only those three.
#
# A product file may name a package module whose moduledoc tier is public or
# extension, or one a context exports in `ops/contexts.exs` (`platform/FR-060`).
#
# `reaches` holds what a file names that no dependency of its package defines, each
# with why no dependency can declare it. The `layers` gate and `platform/FR-067`
# read it, and a row whose file no longer names the module fails `platform/FR-067`.
%{
  mode: :blocking,
  ceiling: 0,
  reaches: %{
    "packages/lagrange_model_access/lib/lagrange/model_access/platform_ports/workspace.ex" =>
      {[Lagrange.Hosting.Extension, Lagrange.Hosting.PlatformPort],
       "the platform's hosting port resolves to hosting's own adapter when hosting is registered; " <>
         "hosting depends on this package, so a dependency here would be a cycle"},
    "packages/lagrange_host/lib/lagrange_host/molecule.ex" =>
      {[Gatehouse.HeavyRun],
       "a real scenario takes its turn where Gatehouse is loaded; a product has Gatehouse only " <>
         "in dev and test, so a dependency here would diverge from its `only:`"},
    "packages/lagrange_host/lib/mix/tasks/host.deploy.ex" =>
      {[Gatehouse.Events, Gatehouse.Lessons],
       "a deploy's outcome reaches the lessons journal and its `deploy_run` events where " <>
         "Gatehouse is loaded; a product has Gatehouse only in dev and test, so a dependency " <>
         "here would diverge from its `only:`"},
    "packages/lagrange_host/lib/mix/tasks/host.rehearse.ex" =>
      {[Gatehouse.HeavyRun],
       "a fixture rehearsal takes its turn where Gatehouse is loaded, as a scenario does; " <>
         "a product has Gatehouse only in dev and test, so a dependency here would diverge"},
    "packages/lagrange_kernel/lib/lagrange/platform_release_template.ex" =>
      {[Gatehouse.StaleDependents],
       "the test template marks its stale dependency builds where Gatehouse is loaded; the " <>
         "kernel has Gatehouse only in test, so a dependency here would diverge from its `only:`"},
    "packages/lagrange_test_kit/lib/lagrange_test_kit.ex" =>
      {[Lagrange.Platform.Standalone, Lagrange.Platform.Suite],
       "start_platform/1 and migration_paths/0 run in a suite on the kernel; the kernel's " <>
         "tests depend on this package, so a dependency back would be a cycle"},
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/connection.ex" =>
      {[Lagrange.Engine, Lagrange.Platform.TestRepo],
       "an upgrader's tables of what a product's files spell; nothing calls these, and the " <>
         "kernel sits below the packages that define them"},
    "packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.upgrade.ex" =>
      {[
         Lagrange.Engine,
         Lagrange.Engine.Admission,
         Lagrange.Engine.Clock,
         Lagrange.Engine.Flow,
         Lagrange.Engine.Flow.Runner,
         Lagrange.Engine.Port.AgentRuns,
         Lagrange.Engine.Port.AgentRuns.Refused,
         Lagrange.Engine.Run.Request.Refused,
         Lagrange.Engine.RunWorkspace,
         Lagrange.Engine.StageProducts,
         Lagrange.Engine.Workers.StageWorker,
         LagrangeWeb.Hooks,
         LagrangeWeb.Router,
         LagrangeWeb.RunFeed,
         LagrangeWeb.Shell.BudgetGate,
         LagrangeWeb.Shell.Canvas,
         LagrangeWeb.Shell.Canvas.AgentCursors,
         LagrangeWeb.Shell.CapabilityTier,
         LagrangeWeb.Shell.Chat,
         LagrangeWeb.Shell.Composer,
         LagrangeWeb.Shell.Gate,
         LagrangeWeb.Shell.Guide,
         LagrangeWeb.Shell.Header,
         LagrangeWeb.Shell.Hooks,
         LagrangeWeb.Shell.LandingArrangement,
         LagrangeWeb.Shell.Layout,
         LagrangeWeb.Shell.Live,
         LagrangeWeb.Shell.Live.CapabilityTier,
         LagrangeWeb.Shell.Live.ErrorPane,
         LagrangeWeb.Shell.Live.RailPane,
         LagrangeWeb.Shell.Live.RunFeed,
         LagrangeWeb.Shell.Live.TranscriptPane,
         LagrangeWeb.Shell.Live.TranscriptPane.Host,
         LagrangeWeb.Shell.Pane,
         LagrangeWeb.Shell.Panes,
         LagrangeWeb.Shell.Plan,
         LagrangeWeb.Shell.ProjectArrangement,
         LagrangeWeb.Shell.Rail,
         LagrangeWeb.Shell.Rail.Presenter,
         LagrangeWeb.Shell.ResizeHandle,
         LagrangeWeb.Shell.Router,
         LagrangeWeb.Shell.Settings.Members,
         LagrangeWeb.Shell.Settings.Notifications,
         LagrangeWeb.Shell.SettingsCard,
         LagrangeWeb.Shell.SettingsLayout,
         LagrangeWeb.Shell.State,
         LagrangeWeb.Shell.Suggestions,
         LagrangeWeb.Shell.Tiers,
         LagrangeWeb.Shell.Transcript.Presenter,
         LagrangeWeb.Shell.Type,
         LagrangeWeb.Shell.Vocabulary,
         LagrangeWeb.Shell.Waiting,
         LagrangeWeb.Shell.Wording,
         LagrangeWeb.Shell.WorkspaceViews
       ],
       "an upgrader's table of the engine and web kit names a product spells and what " <>
         "they move to (`engine/FR-547`, `engine/FR-574`, `web-shell/FR-445`); nothing calls " <>
         "these, and the kernel sits below both"},
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/test_helper.ex" =>
      {[
         Lagrange.Engine,
         Lagrange.Engine.Config,
         Lagrange.Engine.Supervisor,
         Lagrange.Engine.TestSupervisor,
         Lagrange.Platform.TestRepo,
         Lagrange.Storage.Extension,
         LagrangeTestKit.Database
       ],
       "an upgrader's tables of what a product's test helpers spell; nothing calls these, " <>
         "and the kernel sits below the packages that define them"},
    "packages/lagrange_kernel/lib/lagrange/product/upgrade/layout.ex" =>
      {[
         Lagrange.Assets.Asset,
         Lagrange.Engine,
         Lagrange.Engine.Roles.Model,
         Lagrange.Engine.Tenants.ActiveCache,
         Lagrange.Storage.Filesystem
       ],
       "an upgrader's table of config keys a product held; nothing calls these, and the " <>
         "kernel sits below the packages that define them"}
  },
  layers: [
    library: [
      "packages/lagrange_boundary/",
      "packages/lagrange_resource/",
      "packages/live_optimistic/",
      "packages/lagrange_site/",
      "packages/lagrange_browser/",
      "packages/lagrange_canvas/",
      "packages/lagrange_payments/",
      "packages/lagrange_test_kit/",
      "packages/lagrange_host/",
      "packages/gatehouse/",
      "packages/gatehouse_seat/",
      "packages/gatehouse_openspec/",
      "packages/lagrange_loop/"
    ],
    tenant_runtime: [
      "packages/lagrange_app/",
      "packages/lagrange_gen/"
    ],
    platform_client: [
      "packages/lagrange_ai/"
    ],
    platform: [
      "packages/lagrange_kernel/",
      "packages/lagrange_billing/",
      "packages/lagrange_storage/",
      "packages/lagrange_platform/"
    ],
    framework: [
      "packages/lagrange_engine/",
      "packages/lagrange_admin_kit/",
      "packages/lagrange_model_access/",
      "packages/lagrange_observability/",
      "packages/lagrange_test_kit_web/",
      "packages/lagrange_web_kit/",
      "packages/lagrange_hosting/"
    ],
    capability: [],
    product: %{console: ["apps/lagrange_console/lib/"]}
  ]
}
