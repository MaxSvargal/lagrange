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
    "packages/lagrange_resource/lib/lagrange/config.ex" =>
      {[LagrangeTestKit.Config],
       "a product's test build reads the kit's overlay by name; this package has the kit only " <>
         "in test, so a dependency here would put the kit into a release"},
    "packages/lagrange_test_kit/lib/lagrange_test_kit/switch.ex" =>
      {[Lagrange.Config],
       "the kit asks the reader for its overlay where the resource package is loaded; that " <>
         "package's tests depend on this one, so a dependency back would be a cycle"},
    "packages/lagrange_observability/lib/lagrange/observability/catalog.ex" =>
      {[LagrangeWeb.Experiments],
       "the experiment counters exist when the web kit's config declares experiments; the " <>
         "module is that config's key, read as data through `Lagrange.Config`, and the web kit " <>
         "does not depend on observability, so a dependency either way would join two layers"},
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
    "packages/gatehouse/lib/gatehouse/step_run.ex" =>
      {[Gatehouse.OpenSpec.TaskLedger],
       "`mix gatehouse.step task_ledger` runs the OpenSpec package's step where that package is " <>
         "loaded; it depends on this one, so a dependency here would be a cycle"},
    "packages/lagrange_kernel/lib/lagrange/platform_release_template.ex" =>
      {[Gatehouse.StaleDependents],
       "the test template marks its stale dependency builds where Gatehouse is loaded; the " <>
         "kernel has Gatehouse only in test, so a dependency here would diverge from its `only:`"},
    "packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex" =>
      {[Gatehouse.Base],
       "the check reads the base of the precommit where Gatehouse is loaded, else the local " <>
         "`main`; the kernel has Gatehouse only in test, so a dependency here would diverge " <>
         "from its `only:`"},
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
         Lagrange.Engine.Workers.RunReconcileWorker,
         Lagrange.Engine.Workers.StageWorker,
         Lagrange.Hosting.Publish.MigrationClassifier,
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
         LagrangeWeb.Shell.WorkspaceViews,
         LagrangePayments.Provider
       ],
       "an upgrader's table of the engine, web kit and payments names a product spells and " <>
         "what they move to (`engine/FR-547`, `engine/FR-574`, `web-shell/FR-445`, " <>
         "`platform/FR-362`); nothing calls these, and the kernel sits below them"},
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
         "kernel sits below the packages that define them"},
    "packages/gatehouse/lib/gatehouse/config.ex" =>
      {[LagrangeTestKit.ExtensionPointCase],
       "a settings point's `contract_test:` names the case a contributor runs " <>
         "(`platform/FR-267`); nothing here calls it, and the test kit depends on Gatehouse, " <>
         "so a dependency here would be a cycle"},
    "packages/gatehouse/lib/gatehouse/tier.ex" =>
      {[Lagrange.Extension],
       "the contract version is read where `lagrange_resource` is loaded; Gatehouse runs in " <>
         "products without Lagrange packages, so a dependency here would add one to each"},
    "packages/lagrange_gen/lib/lagrange_gen/gate_defaults.ex" =>
      {[
         Lagrange.Engine.StageRunner,
         Lagrange.Engine.StageSupervisor,
         Lagrange.Http,
         Lagrange.Owner
       ],
       "a product's gate rows name the modules its source rules check, each only when its " <>
         "dependencies hold the package that defines it (`gates/FR-067`); nothing here calls " <>
         "them, and the generator sits below the kernel and engine that define most of them"},
    "packages/lagrange_host/lib/lagrange_host/platform.ex" =>
      {[Gatehouse.Estate],
       "the estate is read where Gatehouse is loaded, through `apply/3` as " <>
         "`Gatehouse.HeavyRun` is; a product has Gatehouse only in dev and test, so a " <>
         "dependency here would diverge from its `only:`"},
    "packages/lagrange_host/lib/mix/tasks/lagrange.platform.ex" =>
      {[Gatehouse.Estate],
       "the estate is located where Gatehouse is loaded, through `apply/3` as " <>
         "`Gatehouse.HeavyRun` is; a product has Gatehouse only in dev and test, so a " <>
         "dependency here would diverge from its `only:`"},
    "packages/lagrange_host/lib/lagrange_host/playbook.ex" =>
      {[LagrangeTestKit.ExtensionPointCase],
       "a manifest point's `contract_test:` names the case a contributor runs " <>
         "(`platform/FR-267`); nothing here calls it, and `lagrange_host` has the test kit " <>
         "only in test"},
    "packages/lagrange_kernel/lib/lagrange/tenancy/lifecycle.ex" =>
      {[LagrangeTestKit.ExtensionPointCase],
       "the participants point's `contract_test:` names the case a contributor runs " <>
         "(`platform/FR-267`); nothing here calls it, and the kernel has the test kit only " <>
         "in test"},
    "packages/lagrange_resource/lib/lagrange/extension.ex" =>
      {[LagrangeTestKit.ExtensionPointCase],
       "each callback point's `contract_test:` names the case a contributor runs " <>
         "(`platform/FR-267`); nothing here calls it, and this package has the test kit " <>
         "only in test"},
    "packages/lagrange_test_kit/lib/lagrange_test_kit/extension_point_case.ex" =>
      {[Lagrange.Extension.Points],
       "the case gathers a contribution in the owning package's suite, where " <>
         "`lagrange_resource` is loaded; that package's tests depend on this one, so a " <>
         "dependency back would be a cycle"},
    "packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_content.ex" =>
      {[Lagrange.Config, Lagrange.Tenancy.Lifecycle],
       "assert_declared/1 runs in a suite on the kernel; the kernel's tests depend on this " <>
         "package, so a dependency back would be a cycle"}
  },
  layers: [
    library: [
      "packages/lagrange_boundary/",
      "packages/lagrange_models/",
      "packages/lagrange_resource/",
      "packages/live_optimistic/",
      "packages/lagrange_site/",
      "packages/lagrange_browser/",
      "packages/lagrange_canvas/",
      "packages/lagrange_payments/",
      "packages/payment_providers/",
      "packages/order_core/",
      "packages/visitor_sign_in/",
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
