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
# A package's role is the layer that names its directory (`platform/FR-011`).
# `tenant_runtime` and `platform_client` sit below `framework` and above
# `library`; a tenant application installs only those three.
#
# `public` lists modules outside `ops/contexts.exs` that a product file may
# name (the shell's components, a package's API). A module a context exports
# in `ops/contexts.exs` is public already.
%{
  mode: :blocking,
  ceiling: 0,
  public: [
    # The engine's behaviours and DSLs a product pipeline implements.
    # Tools, checks, flows, invariants and sources.
    Axonn.Engine.Check,
    Axonn.Engine.Check.Context,
    Axonn.Engine.Declaration,
    Axonn.Engine.Flow,
    Axonn.Engine.Flow.Context,
    Axonn.Engine.Flow.Step,
    Axonn.Engine.Invariant,
    Axonn.Engine.Lifecycle,
    Axonn.Engine.Observer,
    Axonn.Engine.Pipeline.Dsl,
    Axonn.Engine.Pipeline.Info,
    Axonn.Engine.Pipeline.Stage,
    Axonn.Engine.ProfileSource,
    Axonn.Engine.PromptSource,
    Axonn.Engine.Restorable,
    Axonn.Engine.Tool,
    Axonn.Engine.Tool.Context,
    # Billing's plan and subscription a product's pricing page reads.
    Axonn.Billing.Plan,
    Axonn.Billing.Subscription,
    # The Telegram update verifier a product's webhook source names.
    Axonn.Accounts.Notification.Telegram.Updates,
    # The repository macro a product's repo uses.
    Axonn.Platform.Repo,
    # The admin endpoint's telemetry a product's dashboard mounts.
    AxonnAdminWeb.Telemetry,
    # The /agents/live snapshot feed a product supervises.
    AxonnAdminWeb.AtlasLive.Feed,
    # The admin kit a product mounts and its admin pages render and act with.
    AxonnAdminKit.Endpoint,
    AxonnAdminWeb,
    AxonnAdminWeb.AdminLayout,
    AxonnAdminWeb.CustomerOrigins,
    AxonnAdminWeb.Filters.OneOf,
    AxonnAdminWeb.Format,
    AxonnAdminWeb.ItemAction,
    AxonnAdminWeb.Links,
    AxonnAdminWeb.LiveResource,
    AxonnAdminWeb.OpenAction,
    AxonnAdminWeb.ProductAdmin,
    AxonnAdminWeb.ProductAdmin.Info,
    AxonnAdminWeb.PromptPreview,
    AxonnAdminWeb.Routes,
    AxonnAdminWeb.RunSection,
    AxonnAdminWeb.ScreenGuard,
    AxonnAdminWeb.StepUp,
    AxonnAdminWeb.Swimlanes,
    AxonnAdminWeb.TenantSection,
    # The shell's UI kit, the components every product page renders with.
    AxonnWeb.Shell.UI.ActionButton,
    AxonnWeb.Shell.UI.ActionGroup,
    AxonnWeb.Shell.UI.Avatar,
    AxonnWeb.Shell.UI.Button,
    AxonnWeb.Shell.UI.Card,
    AxonnWeb.Shell.UI.Checkbox,
    AxonnWeb.Shell.UI.Collapsible,
    AxonnWeb.Shell.UI.Dialog,
    AxonnWeb.Shell.UI.DropdownMenu,
    AxonnWeb.Shell.UI.Form,
    AxonnWeb.Shell.UI.IllustratedMessage,
    AxonnWeb.Shell.UI.InlineAlert,
    AxonnWeb.Shell.UI.Input,
    AxonnWeb.Shell.UI.Popover,
    AxonnWeb.Shell.UI.Progress,
    AxonnWeb.Shell.UI.ProgressCircle,
    AxonnWeb.Shell.UI.ScrollArea,
    AxonnWeb.Shell.UI.SegmentedControl,
    AxonnWeb.Shell.UI.Separator,
    AxonnWeb.Shell.UI.Skeleton,
    AxonnWeb.Shell.UI.Switch,
    AxonnWeb.Shell.UI.Tabs,
    AxonnWeb.Shell.UI.Textarea,
    AxonnWeb.Shell.UI.ToggleGroup,
    # The shell's panes, rail, canvas and transcript a product studio composes.
    AxonnWeb.Shell,
    AxonnWeb.Shell.BudgetGate,
    AxonnWeb.Shell.Canvas,
    AxonnWeb.Shell.Canvas.AgentCursors,
    AxonnWeb.Shell.Canvas.Presenter,
    AxonnWeb.Shell.CapabilityTier,
    AxonnWeb.Shell.Composer,
    AxonnWeb.Shell.CoreComponents,
    AxonnWeb.Shell.Declarations,
    AxonnWeb.Shell.Draft,
    AxonnWeb.Shell.Gate,
    AxonnWeb.Shell.Guide,
    AxonnWeb.Shell.Header,
    AxonnWeb.Shell.Live,
    AxonnWeb.Shell.Live.Activity,
    AxonnWeb.Shell.Live.CapabilityTier,
    AxonnWeb.Shell.Live.ClientScope,
    AxonnWeb.Shell.Live.Drafts,
    AxonnWeb.Shell.Live.ErrorPane,
    AxonnWeb.Shell.Live.FirstResponse,
    AxonnWeb.Shell.Live.RailPane,
    AxonnWeb.Shell.Live.RunFeed,
    AxonnWeb.Shell.Live.Routes,
    AxonnWeb.Shell.Live.TranscriptPane,
    AxonnWeb.Shell.Live.TranscriptPane.Host,
    AxonnWeb.Shell.Pane,
    AxonnWeb.Shell.Panes,
    AxonnWeb.Shell.Plan,
    AxonnWeb.Shell.Rail,
    AxonnWeb.Shell.Rail.Changes,
    AxonnWeb.Shell.Rail.Presenter,
    AxonnWeb.Shell.Redraw,
    AxonnWeb.Shell.ResizeHandle,
    AxonnWeb.Shell.SettingsCard,
    AxonnWeb.Shell.SettingsLayout,
    AxonnWeb.Shell.Settings.Members,
    AxonnWeb.Shell.Settings.Notifications,
    AxonnWeb.Shell.State,
    AxonnWeb.Shell.Suggestions,
    AxonnWeb.Shell.Tiers,
    AxonnWeb.Shell.Type,
    AxonnWeb.Shell.Vocabulary,
    AxonnWeb.Shell.Wording,
    # The web foundation a product route mounts: internal endpoint, auth, plugs,
    # hooks, gettext and formatting.
    AxonnWeb,
    AxonnWeb.AssetController,
    AxonnWeb.Auth.IdentityForm,
    AxonnWeb.Auth.ResetForm,
    AxonnWeb.Auth.Throttle,
    AxonnWeb.Auth.Throttle.Counter,
    AxonnWeb.Auth.Throttle.Source,
    AxonnWeb.AuthController,
    AxonnWeb.AuthOverrides,
    AxonnWeb.Format,
    AxonnWeb.FrontDoorAuthOverrides,
    AxonnWeb.Gettext,
    AxonnWeb.IdentityAnnouncement,
    AxonnWeb.InvitationController,
    AxonnWeb.InvitationHTML,
    AxonnWeb.InternalEndpoint,
    AxonnWeb.Interaction,
    AxonnWeb.Layouts,
    AxonnWeb.Live.LocaleHook,
    AxonnWeb.Live.MembershipHook,
    AxonnWeb.Live.PasskeyOffer,
    AxonnWeb.Live.SandboxHook,
    AxonnWeb.Live.ScopeHook,
    AxonnWeb.LiveUserAuth,
    AxonnWeb.OrganizationController,
    AxonnWeb.OrganizationHTML,
    AxonnWeb.Plugs.BackgroundAnswer,
    AxonnWeb.Plugs.BindOrganization,
    AxonnWeb.Plugs.LoadScope,
    AxonnWeb.Plugs.Locale,
    AxonnWeb.Plugs.RawBody,
    AxonnWeb.Plugs.RequireUser,
    AxonnWeb.Plugs.TakePasskeyOffer,
    AxonnWeb.Plugs.UnchangedSession,
    AxonnWeb.Telemetry,
    AxonnWeb.TenantSession,
    AxonnWeb.Validator,
    AxonnWeb.WebhookController,
    # The web kit both apps' endpoints, controllers and live views call.
    AxonnWebKit.CSP,
    AxonnWebKit.Download,
    AxonnWebKit.Download.ByteRange,
    AxonnWebKit.Download.ChunkedResponse,
    AxonnWebKit.Download.Zip,
    AxonnWebKit.Download.ZipSink,
    AxonnWebKit.LiveAuth,
    AxonnWebKit.Origin,
    AxonnWebKit.SecurityHeaders
  ],
  layers: [
    library: [
      "packages/axonn_resource/",
      "packages/axonn_site/",
      "packages/axonn_fonts/",
      "packages/axonn_media/",
      "packages/axonn_browser/",
      "packages/axonn_canvas/",
      "packages/axonn_payments/",
      "packages/axonn_test_kit/",
      "packages/gatehouse/",
      "packages/gatehouse_openspec/"
    ],
    tenant_runtime: [
      "packages/axonn_app/",
      "packages/axonn_gen/"
    ],
    platform_client: [
      "packages/axonn_ai/"
    ],
    platform: [
      "packages/axonn_platform/",
      "packages/axonn_model_access/"
    ],
    framework: [
      "packages/axonn_engine/",
      "packages/axonn_admin_kit/",
      "packages/axonn_observability/",
      "packages/axonn_test_kit_web/",
      "packages/axonn_web_kit/"
    ],
    capability: [],
    product: %{
      reelsberry: ["apps/reelsberry/lib/"],
      axonn: [
        "apps/axonn/lib/axonn.ex",
        "apps/axonn/lib/axonn/application.ex",
        "apps/axonn/lib/axonn/application/",
        "apps/axonn/lib/axonn/build/",
        "apps/axonn/lib/axonn/design/",
        "apps/axonn/lib/axonn/hosting/",
        "apps/axonn/lib/axonn/release/",
        "apps/axonn/lib/axonn/release.ex",
        "apps/axonn/lib/axonn/repo.ex",
        "apps/axonn/lib/axonn/routing/",
        "apps/axonn/lib/axonn/studio/",
        "apps/axonn/lib/axonn/studio.ex",
        "apps/axonn/lib/mix/",
        "apps/axonn_admin/lib/",
        "apps/axonn_web/lib/axonn_web/plugs/cold_start.ex",
        "apps/axonn_web/lib/axonn_web/plugs/front_door.ex",
        "apps/axonn_web/lib/"
      ]
    }
  ]
}
