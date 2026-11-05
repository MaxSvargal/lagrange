defmodule Lagrange.Engine.Run do
  @moduledoc """
  The authoritative durable state of one execution of the pipeline.

  ## The stage lease

  `stage_lease_holder` and `stage_lease_expires_at` say which node runs the
  run's stage and until when. Only one holder's lease is live at a time, and
  only the holder's keeper renews it. A lease that lapsed is resumed by
  `:settle_lapsed_stage`, counting one `stage_resumes`, until
  `resume_allowance` is spent and the run is stranded.

  A run's state is a database row, not process state, so it survives its
  process, its node and a restart of both.

  `completed`, `failed`, `cancelled` and `expired` are distinct, and
  `terminal_cause` is a **closed atom set**, so the database refuses a
  collapsed cause on write. `:not_implemented` is in it so a role stub terminates
  distinguishably instead of reporting success.

  ## At most one active run per thread is an index

      CREATE UNIQUE INDEX engine_runs_one_active_per_thread
        ON engine_runs (thread_id)
        WHERE state IN ('running', 'awaiting_input');

  Only the database can refuse the second of two concurrent starts across nodes; a
  read-then-write check races under exactly the load that matters.

  ⚠️ `awaiting_input` is inside the index: a run parked at a gate still owns its
  thread, or a second run starts and both resume into one environment.

  ⚠️ Declared as a `custom_indexes` entry with `where:`, never hand-edited into a
  migration, so `mix ash.codegen` regenerates it from the resource.

  `project_id` and `environment_id` are copied from the thread: admission and
  reconciliation read them with no tenant context and must not join to find them.

  ⚠️ `scope_snapshot` is every stage's tenant source: a resumed stage has no ambient
  scope, so deriving the tenant elsewhere passes in-process and fails on resume.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [
      Lagrange.Resource.PlatformRepo,
      Lagrange.Engine.Run.Lifecycle,
      Lagrange.Engine.Run.Reads,
      Lagrange.Engine.Run.Lease,
      Lagrange.Engine.Run.Spend,
      Lagrange.Engine.Run.Records
    ],
    extensions: [
      AshStateMachine,
      AshOban,
      AshJsonApi.Resource,
      Lagrange.Resource,
      Lagrange.Resource.OperatorAccess,
      Lagrange.Resource.Effects
    ],
    authorizers: [Ash.Policy.Authorizer]

  @doc """
  The states that hold a thread's single slot.

  Includes `awaiting_input`: a run parked at a gate still owns its thread.
  """
  @spec thread_slot_states() :: [atom()]
  defdelegate thread_slot_states, to: Lagrange.Engine.Run.Lifecycle

  @doc """
  The states that consume execution capacity.

  Excludes `awaiting_input`. See `Lagrange.Engine.Run.Lifecycle` on why this is not the
  same list as `thread_slot_states/0`.
  """
  @spec executing_states() :: [atom()]
  defdelegate executing_states, to: Lagrange.Engine.Run.Lifecycle

  @doc """
  The states a run can end in (`FR-033`).

  Exported so callers read the list rather than restate it.
  """
  @spec terminal_states() :: [atom()]
  defdelegate terminal_states, to: Lagrange.Engine.Run.Lifecycle

  @doc """
  The cutoff `:stranded`'s `stale_before` argument defaults to: now, minus the
  platform's own no-output bound. The same computation a product's own
  sweep of its items uses, off
  `Lagrange.Engine.Models.silence_ms/0` rather than off a literal,
  so raising or lowering the one setting moves both sweeps with it.
  """
  @spec default_stale_before() :: DateTime.t()
  def default_stale_before do
    DateTime.add(
      Lagrange.Engine.Clock.now(),
      -Lagrange.Engine.Models.silence_ms(),
      :millisecond
    )
  end

  @doc """
  When a stage lease taken or renewed now runs out: now
  plus `lease_ms` from `config :lagrange_engine, Lagrange.Engine.StageRunner`.

  ⚠️ Computed here, in Elixir, and compared against `now()` in the database
  by `:take_stage_lease` and `:lapsed_stages`. One node's clock writes the
  expiry and the database's reads it, so a skew between them shortens or
  lengthens the window by the skew, never more. The window is ninety seconds
  against renewals every thirty, which absorbs any skew NTP leaves.
  """
  @spec stage_lease_expiry() :: DateTime.t()
  def stage_lease_expiry do
    lease_ms =
      :lagrange_engine
      |> Lagrange.Config.get_env(Lagrange.Engine.StageRunner, [])
      |> Keyword.get(:lease_ms, 90_000)

    DateTime.add(Lagrange.Engine.Clock.now(), lease_ms, :millisecond)
  end

  postgres do
    table("engine_runs")

    # `agents/FR-398`, `agents/FR-464`: only a house run or a flow run has no
    # thread.
    check_constraints do
      check_constraint(:thread_id, "engine_runs_thread_unless_house",
        check: "thread_id IS NOT NULL OR origin IN ('house', 'flow')",
        message: "a run needs a thread unless it is a house run or a flow run"
      )
    end
  end

  json_api do
    type("run")

    routes do
      base("/runs")
      get(:read)
      post(:request)
    end
  end

  # This resource's rows belong to one tenant,
  # and the read policy above is the enforcement. The declaration is checked --
  # `Lagrange.Resource.Verifiers.TenantIsolation` refuses to compile a resource
  # that claims this and has no policy a reader can grade as saying it.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended here by `Lagrange.Resource.OperatorAccess`. The
    # `:abandoned` and `:stranded` triggers run with
    # `actor_persister: :none`, so without it the policies below would silently
    # filter every run to nothing.
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(always())
    end

    # `agents/FR-398`: a run with no thread is an operator's, through the
    # bypass above, and in no person's list.
    policy action_type(:read) do
      forbid_if(expr(is_nil(thread_id) and origin != :flow))
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # As on `Thread`: on a create the caller supplies `tenant_id`, so the
    # ownership that decides is the **thread's**, which is persisted.
    #
    # `:admit_house` has no thread; `Lagrange.Engine.Validations.RunHome` admits
    # it for an operator in their house tenant only, naming the pipeline.
    policy action_type(:create) do
      authorize_if(action(:admit_house))

      # `agents/FR-464`: a flow run belongs to the tenant that admits it.
      authorize_if(Lagrange.Engine.Run.Checks.AdmitsOwnFlow)

      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent, parent: Lagrange.Engine.Thread, attribute: :thread_id}
      )
    end

    # The platform's figures are for the platform admin,
    # whom the bypass above lets through. A tenant is refused rather than
    # shown its own slice: this is not a tenant screen.
    policy action(:performance) do
      forbid_if(always())
    end

    policy action_type(:read) do
      authorize_if({Lagrange.Scope.Checks.Granted, grant: "runs:read"})
    end

    policy action(:request) do
      authorize_if({Lagrange.Scope.Checks.Granted, grant: "runs:write"})
    end

    # `engine/FR-571`: undoing what a run left done acts on the run, so a token
    # needs the write grant. Membership is the action's own check.
    policy action(:compensate) do
      authorize_if({Lagrange.Scope.Checks.Granted, grant: "runs:write"})
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # Denormalised from the thread -- see the moduledoc. `nil` on a house run.
    attribute :project_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    # A flow run's input (`agents/FR-464`), read by its steps as `state["input"]`.
    attribute :input, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    # The run whose `flow` step started this one, and what its ending does
    # to this one (`agents/FR-468`).
    attribute(:parent_run_id, :uuid, public?: true)

    attribute :parent_policy, :atom do
      public?(true)
      constraints(one_of: [:cancel, :detach])
    end

    # The instruction that caused this run: the person's text. `Stage.input`
    # is the Planner's handoff, derived from this once at admission.
    #
    # ⚠️ `allow_nil? false`: a null would be a conversation with an empty user turn.
    attribute :instruction, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    # Queryable at any moment. Nullable: a run that has been admitted
    # but has not started is not in any stage, and inventing one would make
    # "which role is running" answerable before any role is.
    attribute :current_stage, Lagrange.Engine.Role do
      public?(true)
    end

    # Recorded, not inferred. A resumed or restarted run must be able
    # to say where it began, and reconstructing that from the stage rows
    # requires them all to still be there.
    attribute :starting_stage, Lagrange.Engine.Role do
      allow_nil?(false)
      public?(true)
    end

    # Set when a role fails terminally; `nil` otherwise. Separate
    # from `current_stage` because a failed run's "where was it" and "where did
    # it break" are the same only by coincidence.
    attribute :failed_stage, Lagrange.Engine.Role do
      public?(true)
    end

    # The type carries a label and description for every cause, so the surfaces
    # that show a run's ending never humanize the atom.
    attribute :terminal_cause, Lagrange.Engine.TerminalCause do
      public?(true)
    end

    # Whether this run is holding one of its tenant's concurrent-run slots.
    # Written by `:start` and `:resume`, cleared by
    # `Lagrange.Engine.Changes.ReleaseTenantSlot` on every transition that stops
    # execution.
    #
    # ⚠️ Not inferable from `state`: the slot is reserved **before** the run starts,
    # in a separate statement, so an `:admitted` run can hold one. Inferring it would
    # leak the slot a crash in that window created.
    # `engine/FR-557`: the record a flow run was admitted for, as a resource
    # module name and a primary key. A reference, not a relationship: the
    # product's resource lives in a domain the engine cannot name.
    attribute :subject_resource, :string do
      public?(true)
    end

    attribute :subject_id, :string do
      public?(true)
    end

    # `engine/FR-553`: the flow's settings the run was admitted with, as the
    # flow's schema dumps them, and the tenant row's version, `nil` when only
    # code defaults applied. Pinned by `Run.Changes.PinSettings`; no step
    # reads the row after admission.
    attribute :settings, :map do
      allow_nil?(false)
      public?(true)
      writable?(false)
      default(%{})
    end

    attribute :settings_version, :integer do
      public?(true)
      writable?(false)
    end

    attribute :holds_tenant_slot?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # Whether this run's undecoded harness output is being kept on disk. Off
    # unless someone turned it on: `:admit` reads the tenant's default, and
    # nothing else writes it.
    #
    # ⚠️ `allow_nil?: false`: "was the raw stream kept?" is what the retention
    # sweep and an operator ask, and a wrong guess is a leak or a crash.
    attribute :capture_raw_stream?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # Tenant and actor as of run start -- **the** tenant source for every stage.
    attribute :scope_snapshot, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :route, Lagrange.Engine.RouteName do
      allow_nil?(false)
      public?(true)
    end

    # `agents/FR-393`: the declared name of the pipeline the run reads its
    # stages from. Stored as a name, never a module, and never reinterpreted.
    attribute :pipeline, Lagrange.Engine.PipelineName do
      allow_nil?(false)
      public?(true)
      default(&Lagrange.Engine.Pipelines.default/0)
    end

    attribute :route_decided_by, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Lagrange.Engine.Routes.deciders())
    end

    attribute :route_reason, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Lagrange.Engine.Routes.reasons())
    end

    attribute :route_facts, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    attribute :origin, :atom do
      allow_nil?(false)
      public?(true)
      default(:live)
      constraints(one_of: Lagrange.Engine.Routes.origins())
    end

    attribute :executor_mode, :atom do
      allow_nil?(false)
      public?(true)
      default(:live)
      constraints(one_of: [:live, :record, :replay])
    end

    attribute(:experiment_arm_id, :uuid, public?: true)

    attribute(:admitted_at, :utc_datetime_usec, public?: true)
    attribute(:started_at, :utc_datetime_usec, public?: true)
    attribute(:terminated_at, :utc_datetime_usec, public?: true)

    # When this run's events were archived and compacted (`agents/FR-431`):
    # set, its full stream is read from `Lagrange.Engine.RunArchive`.
    attribute(:events_archived_at, :utc_datetime_usec, public?: true)

    # The sentence this run came from, or nil for a run no sentence started.
    # A plain column rather than a `belongs_to`: nothing reads the message
    # through this record, and `Lagrange.Engine.Changes.SettleMessage` settles it
    # by id.
    attribute(:message_id, :uuid, public?: true)

    # Who is running this run's stage, and until when. A run has at most one stage
    # in flight, so the lease is the run's, not the stage row's.
    #
    # ⚠️ The holder is `"<node>/<boot id>"` (`Lagrange.Engine.StageRunner.holder/0`),
    # never the node alone: a node that restarts must not mistake the leases
    # its previous boot held for its own and keep renewing a stage nobody runs.
    #
    # Both nil means no stage is running under a lease. A holder with an
    # expiry in the past is a stage whose node stopped: `:lapsed_stages`
    # finds it and `:settle_lapsed_stage` resumes or strands it.
    attribute(:stage_lease_holder, :string, public?: true)
    attribute(:stage_lease_expires_at, :utc_datetime_usec, public?: true)

    # How many times the stage in flight was resumed after its lease lapsed.
    # Bounded by `resume_allowance`; one lapse past it strands the run.
    # Reset by `:advance`, so the allowance is per stage: a long run is not
    # stranded by the deploys that happened across its many stages.
    attribute :stage_resumes, :integer do
      allow_nil?(false)
      default(0)
      public?(true)
      constraints(min: 0)
    end

    # What the run may spend, in USD, settled once at admission from its
    # profile and plan cap (`agents/FR-424`). Raised only by a recorded lift.
    attribute :budget_usd, :decimal do
      allow_nil?(false)
      default(Decimal.new(40))
      public?(true)
      constraints(min: 0)
    end

    # The open reservations of calls in flight (`metering/FR-034`).
    attribute :reserved_usd, :decimal do
      allow_nil?(false)
      default(Decimal.new(0))
      public?(true)
      constraints(min: 0)
    end

    # What settled calls cost, raised by the ledger when it reports more
    # (`metering/FR-035`).
    attribute :spent_usd, :decimal do
      allow_nil?(false)
      default(Decimal.new(0))
      public?(true)
      constraints(min: 0)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    # `nil` on a house run (`agents/FR-398`).
    belongs_to :thread, Lagrange.Engine.Thread do
      allow_nil?(true)
      public?(true)
      attribute_writable?(true)
    end

    # What this run's model calls consumed. Metering keeps the
    # run as an opaque `run_ref` string, not a foreign key, so the join is the
    # filter. Read only by the performance figures.
    has_many :consumption, Lagrange.Engine.HostConsumption do
      no_attributes?(true)
      filter(expr(run_ref == type(parent(id), :string)))
    end

    has_many :stages, Lagrange.Engine.Stage do
      destination_attribute(:run_id)
      public?(true)
    end

    # Read only by the `:stranded` read below: a filter cannot call a function,
    # so `exists(gates, ...)` needs the relationship on this side.
    has_many :gates, Lagrange.Engine.Gate do
      destination_attribute(:run_id)
      public?(true)
    end

    # The run's latest question, in the order
    # `Lagrange.Engine.Continuation` reads (`Gate :for_run`, `inserted_at`
    # ascending, then its last). The `:cut_short` sweep asks about this gate so
    # it selects exactly the runs `Continuation` continues.
    has_one :last_gate, Lagrange.Engine.Gate do
      destination_attribute(:run_id)
      from_many?(true)
      sort(inserted_at: :desc)
      public?(true)
    end

    has_many :events, Lagrange.Engine.RunEvent do
      destination_attribute(:run_id)
      public?(true)
      sort(seq: :asc)
    end

    has_many :artifacts, Lagrange.Engine.Artifact do
      destination_attribute(:run_id)
    end
  end
end
