# Each context's layer (ADR 0008) and the modules other contexts and the
# packages may name (`platform/FR-003`). Read by `Ops.Layers`
# and `Ops.ReferenceLayers`; nothing in a release reads it.
#
# Each `:l1` context has a rank (`platform/FR-012`): it may name only `:l1`
# contexts of lower rank, so two of equal rank never name each other.
#
# A new reference into another context names one of its exports, or adds
# the module to that context's `exports` in the same diff. An export covers
# its own module only. Each Ash domain in `ash_domains` and its resources
# are exported without being listed here (`platform/FR-030`). A product
# checks its own references with `mix gatehouse.graph`.
%{
  "Accounts" => [
    layer: :l1,
    rank: 3,
    exports: [
      Lagrange.Accounts.Binding,
      Lagrange.Accounts.ConfirmationLinkHandoff,
      Lagrange.Accounts.ConfirmationResend,
      Lagrange.Accounts.DomainJoining,
      Lagrange.Accounts.IdentityMail,
      Lagrange.Accounts.IdentityUrl,
      Lagrange.Accounts.Locale,
      Lagrange.Accounts.MailLayout,
      Lagrange.Accounts.Notification,
      Lagrange.Accounts.Notification.Channel,
      Lagrange.Accounts.Notification.Mail,
      Lagrange.Accounts.Notification.Telegram,
      Lagrange.Accounts.Organization,
      Lagrange.Accounts.OrganizationCreation,
      Lagrange.Accounts.PasswordReset,
      Lagrange.Accounts.PlatformRoles,
      Lagrange.Accounts.Telemetry,
      Lagrange.Accounts.VerifyEmailDomain
    ]
  ],
  "Assets" => [
    layer: :l1,
    rank: 6,
    exports: [Lagrange.Assets.Materialization]
  ],
  "Lagrange" => [
    layer: :l1,
    rank: 8,
    exports: [
      Lagrange.AdvisoryLock,
      Lagrange.ChallengeToken,
      Lagrange.Host,
      Lagrange.Json,
      Lagrange.Platform.Application,
      Lagrange.Platform.Config,
      Lagrange.Platform.Drain,
      Lagrange.Platform.Migrations,
      Lagrange.Platform.Ports.Hosting,
      Lagrange.Platform.Ports.Unhosted,
      Lagrange.Platform.Release,
      Lagrange.Platform.Release.Database,
      Lagrange.Platform.Repo.PoolSize,
      Lagrange.Platform.Serving,
      Lagrange.Platform.Starter,
      Lagrange.Platform.Supervisor,
      Lagrange.Poll,
      Lagrange.Secrets,
      Lagrange.Slug
    ]
  ],
  "Billing" => [
    layer: :l1,
    rank: 5,
    exports: [Lagrange.Billing.Providers.Stripe.Request]
  ],
  "Deliverables" => [layer: :l2, exports: []],
  "Effects" => [layer: :l1, rank: 1, exports: []],
  "Outbox" => [
    layer: :l1,
    rank: 0,
    exports: [Lagrange.Outbox.Workers.RunEffect]
  ],
  "Engine" => [
    layer: :l2,
    exports: [
      Lagrange.Engine.Admission,
      Lagrange.Engine.Artifacts,
      Lagrange.Engine.Attachments,
      Lagrange.Engine.Atlas,
      Lagrange.Engine.Atlas.Context,
      Lagrange.Engine.Atlas.Live,
      Lagrange.Engine.Atlas.Mermaid,
      Lagrange.Engine.Budget,
      Lagrange.Engine.Cancellation,
      Lagrange.Engine.Check,
      Lagrange.Engine.Check.Context,
      Lagrange.Engine.Config,
      Lagrange.Engine.Continuation,
      Lagrange.Engine.Conversation,
      Lagrange.Engine.Declaration,
      Lagrange.Engine.Digest,
      Lagrange.Engine.Directives,
      Lagrange.Engine.Escalation,
      Lagrange.Engine.Evals.Experiments,
      Lagrange.Engine.Evals.Experiments.Results,
      Lagrange.Engine.Evals.Replays,
      Lagrange.Engine.Evals.Replays.Command,
      Lagrange.Engine.Evals.Replays.Items,
      Lagrange.Engine.Evals.Replays.Results,
      Lagrange.Engine.Events,
      Lagrange.Engine.Executor.Recording,
      Lagrange.Engine.Explain,
      Lagrange.Engine.Feed,
      Lagrange.Engine.Flow,
      Lagrange.Engine.Flow.Context,
      Lagrange.Engine.Flow.Resume,
      Lagrange.Engine.Flow.Runner,
      Lagrange.Engine.Flow.Step,
      Lagrange.Engine.Flow.Stranded,
      Lagrange.Engine.Flow.StepRegister,
      Lagrange.Engine.Gate.Ask,
      Lagrange.Engine.Gate.InvalidAnswer,
      Lagrange.Engine.GateAnswers,
      Lagrange.Engine.GateKind,
      Lagrange.Engine.Gates,
      Lagrange.Engine.Harness,
      Lagrange.Engine.Harness.Event,
      Lagrange.Engine.Harness.Spec,
      Lagrange.Engine.Invariant,
      Lagrange.Engine.Invariants,
      Lagrange.Engine.Invocations,
      Lagrange.Engine.Lifecycle,
      Lagrange.Engine.Mcp,
      Lagrange.Engine.Mcp.Scope,
      Lagrange.Engine.Meter,
      Lagrange.Engine.Models,
      Lagrange.Engine.Observer,
      Lagrange.Engine.Pause,
      Lagrange.Engine.Pipeline,
      Lagrange.Engine.Pipeline.Dsl,
      Lagrange.Engine.Pipeline.Info,
      Lagrange.Engine.Pipeline.Stage,
      Lagrange.Engine.Pipelines,
      Lagrange.Engine.Port.AgentRuns,
      Lagrange.Engine.Port.EventView,
      Lagrange.Engine.Port.RunView,
      Lagrange.Engine.ProfileSource,
      Lagrange.Engine.Profiles,
      Lagrange.Engine.Profiles.Changes.Validate,
      Lagrange.Engine.Profiles.Changes.Version,
      Lagrange.Engine.Profiles.Context,
      Lagrange.Engine.Profiles.Defaults,
      Lagrange.Engine.Profiles.Explain,
      Lagrange.Engine.Profiles.Files,
      Lagrange.Engine.Profiles.Loader,
      Lagrange.Engine.Profiles.Registry,
      Lagrange.Engine.Profiles.Source,
      Lagrange.Engine.Profiles.Subjects,
      Lagrange.Engine.Profiles.ToolCatalog,
      Lagrange.Engine.Prompt,
      Lagrange.Engine.Prompt.Boundary,
      Lagrange.Engine.Prompt.Fragment,
      Lagrange.Engine.Prompt.Fragments,
      Lagrange.Engine.Prompt.Preview,
      Lagrange.Engine.Prompt.Selected,
      Lagrange.Engine.Prompt.Subject,
      Lagrange.Engine.Prompt.Template,
      Lagrange.Engine.PromptSource,
      Lagrange.Engine.Registry,
      Lagrange.Engine.Restorable,
      Lagrange.Engine.Restore,
      Lagrange.Engine.Role,
      Lagrange.Engine.Roles.Base,
      Lagrange.Engine.Roles.Context,
      Lagrange.Engine.Roles.Method,
      Lagrange.Engine.Roles.Model,
      Lagrange.Engine.Roles.Model.Guard,
      Lagrange.Engine.Roles.Model.Harness,
      Lagrange.Engine.Roles.Model.Harness.Wire,
      Lagrange.Engine.Roles.Model.Identity,
      Lagrange.Engine.Roles.Model.Transcript,
      Lagrange.Engine.Roles.OutputContract,
      Lagrange.Engine.Roles.PromptSections,
      Lagrange.Engine.Roles.Reply,
      Lagrange.Engine.Routes,
      Lagrange.Engine.Run.Request.Refused,
      Lagrange.Engine.RunArchive,
      Lagrange.Engine.RunFactsMove,
      Lagrange.Engine.RunStatus,
      Lagrange.Engine.RunWorkspace,
      Lagrange.Engine.Runtime,
      Lagrange.Engine.Runtime.Watcher,
      Lagrange.Engine.StageRunner,
      Lagrange.Engine.Store,
      Lagrange.Engine.Suggestions,
      Lagrange.Engine.Supervisor,
      Lagrange.Engine.Tenants,
      Lagrange.Engine.Tenants.OnlyWhileActive,
      Lagrange.Engine.TerminalCause,
      Lagrange.Engine.Tool,
      Lagrange.Engine.Tool.Context,
      Lagrange.Engine.Transitions,
      Lagrange.Engine.Waiting,
      Lagrange.Engine.Walls,
      Lagrange.Engine.Workers.StageWorker,
      Lagrange.Engine.Workspace
    ]
  ],
  "Http" => [layer: :l1, rank: 0, exports: [Lagrange.Http, Lagrange.Http.Destination]],
  "Mailer" => [layer: :l1, rank: 0, exports: [Lagrange.Mailer, Lagrange.Mailer.Identity]],
  "Metering" => [
    layer: :l1,
    rank: 4,
    exports: [
      Lagrange.Metering.Bounds,
      Lagrange.Metering.Workers.MeteringWriter
    ]
  ],
  "ModelAccess" => [
    layer: :l2,
    exports: [
      Lagrange.ModelAccess.Api.Provider.Anthropic,
      Lagrange.ModelAccess.Backend,
      Lagrange.ModelAccess.Bounds,
      Lagrange.ModelAccess.Catalog,
      Lagrange.ModelAccess.Cli.Egress,
      Lagrange.ModelAccess.Cli.Events,
      Lagrange.ModelAccess.Cli.Grants,
      Lagrange.ModelAccess.Cli.Invoke,
      Lagrange.ModelAccess.Images,
      Lagrange.ModelAccess.Images.Gemini,
      Lagrange.ModelAccess.Pins,
      Lagrange.ModelAccess.Seed
    ]
  ],
  "Operators" => [
    layer: :l1,
    rank: 4,
    exports: [
      Lagrange.Operators.Audit,
      Lagrange.Operators.Changes.Audit,
      Lagrange.Operators.Checks.ActorIsOperator,
      Lagrange.Operators.Checks.ActorIsOperatorAccount,
      Lagrange.Operators.Commands,
      Lagrange.Operators.Permissions,
      Lagrange.Operators.Totp,
      Lagrange.Operators.Validations.HouseWorkOnly
    ]
  ],
  "Passkeys" => [
    layer: :l1,
    rank: 2,
    exports: [
      Lagrange.Passkeys,
      Lagrange.Passkeys.Challenges,
      Lagrange.Passkeys.Changes.IssueChallenge,
      Lagrange.Passkeys.Changes.Register,
      Lagrange.Passkeys.Preparations.VerifyPasskey,
      Lagrange.Passkeys.Strategy
    ]
  ],
  "Product" => [
    layer: :l1,
    rank: 0,
    exports: [Lagrange.Product, Lagrange.Product.Declaration, Lagrange.Product.Meter]
  ],
  "Storage" => [
    layer: :l1,
    rank: 2,
    exports: [
      Lagrange.Storage.Author,
      Lagrange.Storage.Confinement,
      Lagrange.Storage.Content,
      Lagrange.Storage.Filesystem,
      Lagrange.Storage.Objects,
      Lagrange.Storage.Repository,
      Lagrange.Storage.Repository.Guard,
      Lagrange.Storage.Workspace.Session
    ],
    exports_to: [{Lagrange.Storage.Objects.ProviderGet, ["ModelAccess"]}]
  ],
  "Tenancy" => [
    layer: :l1,
    rank: 1,
    exports: [
      Lagrange.Tenancy.FairEngine,
      Lagrange.Tenancy.FoundingBound,
      Lagrange.Tenancy.Lifecycle,
      Lagrange.Tenancy.Plans,
      Lagrange.Tenancy.ListActiveTenants,
      Lagrange.Tenancy.Stranded,
      Lagrange.Tenancy.TenantName,
      Lagrange.Tenancy.Workers.PurgeTenant,
      Lagrange.Tenancy.Workers.TenantWorker
    ]
  ],
  "Observability" => [
    layer: :l2,
    exports: [Lagrange.Observability.HostDrift]
  ],
  "Tracing" => [layer: :l2, exports: [Lagrange.Tracing]],
  "Verification" => [
    layer: :l1,
    rank: 0,
    exports: [Lagrange.Verification.Resolver]
  ],
  "Webhooks" => [
    layer: :l1,
    rank: 4,
    exports: [
      Lagrange.Webhooks.Inbound
    ]
  ]
}
