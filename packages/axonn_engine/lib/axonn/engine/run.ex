defmodule Axonn.Engine.Run do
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
  use Ash.Resource,
    domain: Axonn.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    extensions: [
      AshStateMachine,
      AshOban,
      AshJsonApi.Resource,
      Axonn.Resource,
      Axonn.Resource.OperatorAccess,
      Axonn.Resource.Effects
    ],
    authorizers: [Ash.Policy.Authorizer]

  alias Axonn.Engine.Run.Effects

  # ⚠️ Two questions, two lists: the thread slot and the tenant cap count
  # different states.
  #
  # At most one actively executing run **per thread**. A run parked at a
  # gate still owns its thread's slot, so `awaiting_input` is in this list, and this
  # is the list the partial unique index names.
  @thread_slot_states [:running, :awaiting_input]

  # A suspended run "consumes no execution capacity and does not count
  # against its tenant's concurrent-run cap". A parked run holds no Oban job, no
  # stage process and no queue slot, so a tenant with its cap's worth of runs at
  # gates can still start one.
  #
  # ⚠️ Module attributes, not functions: the DSL expands before the module's
  # functions exist, and each must be the list its reader names.
  @executing_states [:running]

  # The five actions that end a run, which share the terminal tail below.
  @terminal_actions [:complete, :fail, :cancel, :reroute, :strand, :expire]

  # Four ends, never collapsed. Named as a list because the reconciler,
  # `:release`'s validation and the port's projection all ask "is this over".
  @terminal_states [:completed, :failed, :cancelled, :expired]

  @doc """
  The states that hold a thread's single slot.

  Includes `awaiting_input`: a run parked at a gate still owns its thread.
  """
  @spec thread_slot_states() :: [atom()]
  def thread_slot_states, do: @thread_slot_states

  @doc """
  The states that consume execution capacity.

  Excludes `awaiting_input`. See the attributes above on why this is not the
  same list as `thread_slot_states/0`.
  """
  @spec executing_states() :: [atom()]
  def executing_states, do: @executing_states

  @doc """
  The states a run can end in (`FR-033`).

  Exported so callers read the list rather than restate it.
  """
  @spec terminal_states() :: [atom()]
  def terminal_states, do: @terminal_states

  @doc """
  The cutoff `:stranded`'s `stale_before` argument defaults to: now, minus the
  platform's own no-output bound. The same computation a product's own
  sweep of its items uses, off
  `Axonn.Engine.Models.silence_ms/0` rather than off a literal,
  so raising or lowering the one setting moves both sweeps with it.
  """
  @spec default_stale_before() :: DateTime.t()
  def default_stale_before do
    DateTime.add(
      Axonn.Engine.Clock.now(),
      -Axonn.Engine.Models.silence_ms(),
      :millisecond
    )
  end

  @doc """
  When a stage lease taken or renewed now runs out: now
  plus `lease_ms` from `config :axonn_engine, Axonn.Engine.StageRunner`.

  ⚠️ Computed here, in Elixir, and compared against `now()` in the database
  by `:take_stage_lease` and `:lapsed_stages`. One node's clock writes the
  expiry and the database's reads it, so a skew between them shortens or
  lengthens the window by the skew, never more. The window is ninety seconds
  against renewals every thirty, which absorbs any skew NTP leaves.
  """
  @spec stage_lease_expiry() :: DateTime.t()
  def stage_lease_expiry do
    lease_ms =
      :axonn_engine
      |> Axonn.Config.get_env(Axonn.Engine.StageRunner, [])
      |> Keyword.get(:lease_ms, 90_000)

    DateTime.add(Axonn.Engine.Clock.now(), lease_ms, :millisecond)
  end

  postgres do
    table("engine_runs")
    migration_defaults(clients: ~S|["web"]|)

    # `agents/FR-398`, `agents/FR-464`: only a house run or a flow run has no
    # thread.
    check_constraints do
      check_constraint(:thread_id, "engine_runs_thread_unless_house",
        check: "thread_id IS NOT NULL OR origin IN ('house', 'flow')",
        message: "a run needs a thread unless it is a house run or a flow run"
      )
    end

    custom_indexes do
      index([:tenant_id, :id], name: "engine_runs_tenant_id_id_index", concurrently: true)
      index([:project_plan_id], name: "engine_runs_project_plan_id_index")

      index([:thread_id],
        name: "engine_runs_one_active_per_thread",
        unique: true,
        where: "state IN ('running', 'awaiting_input')",
        message: "this thread already has a run in progress"
      )

      # The sweeps `Axonn.Engine.Workers.RunReconcileWorker` runs scan what is
      # **outstanding**, not what has accumulated.
      #
      # ⚠️ Without partial indexes each sweep scans every run ever executed, slowing
      # in proportion to success. These stay the size of the backlog, and lead with
      # `tenant_id` because each trigger reads them once per tenant.
      index([:tenant_id, :state],
        name: "engine_runs_live",
        where: "state NOT IN ('completed', 'failed', 'cancelled', 'expired')",
        concurrently: true
      )

      # `agents/FR-291` `rerun_after_end`: an admission looks for the thread's
      # run that ended in the last ten minutes.
      index([:thread_id, :terminated_at], name: "engine_runs_thread_ended")

      # Admission reads this on every attempt at a waiting run; the backlog is
      # small and bounded by the cap, while the history is not.
      index([:tenant_id],
        name: "engine_runs_waiting",
        where: "state = 'admitted'"
      )

      # The other half of the counter (see `holds_tenant_slot?`). Scanned only
      # by the reconciler, which needs the exact set rather than a count it was
      # told.
      #
      # ⚠️ The column name is quoted: `?` is illegal in an unquoted identifier, and
      # the unquoted predicate passes every test but dies in the migration (`42601`).
      index([:tenant_id],
        name: "engine_runs_holding_slot",
        where: ~s("holds_tenant_slot?" = true)
      )

      # `:latest_for_thread` and `:latest_for_threads` (`studio/FR-298`).
      index([:thread_id, :inserted_at, :id], name: "engine_runs_by_thread_recent")
      index([:thread_id, :id], name: "engine_runs_thread_id_id_index", concurrently: true)

      # The stranding sweep's set: live runs only. Keyed on `tenant_id, id`, not `updated_at`,
      # so the updates that write `updated_at` stay heap-only; the read re-checks
      # `updated_at` on the heap over the handful of rows in flight.
      #
      # ⚠️ Only `state` is in the predicate. `sandbox_ref IS NULL` and the `NOT EXISTS`
      # clauses are the read's: a predicate that churns on the hot path costs the
      # writes it saves on the reads.
      index([:tenant_id, :id],
        name: "engine_runs_stranded_sweep",
        where: "state IN ('admitted', 'running', 'awaiting_input')",
        concurrently: true
      )

      # For `engine_runs_one_active_per_environment` below: no two concurrent runs
      # modify one project environment's sandbox. Two threads can name one
      # environment, so the thread index does not cover it.
      #
      # ⚠️ NULL `environment_id`s are distinct, so runs with no environment (and no
      # sandbox) never queue behind one another.
      #
      # ⚠️ `awaiting_input` is included: a parked run resumes into that sandbox.
      #
      # `:lapsed_stages` reads `stage_lease_expires_at < now()` over
      # running runs every minute; only running runs hold a lease. Keyed on
      # `tenant_id, id` so a lease renewal stays heap-only; the read re-checks
      # the lease on the heap.
      index([:tenant_id, :id],
        name: "engine_runs_stage_lease",
        where: "state = 'running'",
        concurrently: true
      )

      index([:inserted_at], name: "engine_runs_inserted_at")

      index([:id],
        name: "engine_runs_stage_lease_held",
        where: "stage_lease_holder IS NOT NULL",
        concurrently: true
      )

      index([:parent_run_id],
        name: "engine_runs_children",
        where: "parent_run_id IS NOT NULL"
      )

      # `agents/FR-393`: the admin reads one pipeline's runs at a time.
      index([:pipeline, :inserted_at],
        name: "engine_runs_pipeline_inserted_at_index",
        concurrently: true
      )

      index([:route, :inserted_at], name: "engine_runs_route_inserted_at")
      index([:route, :id], name: "engine_runs_route_id_index", concurrently: true)

      index([:experiment_arm_id],
        name: "engine_runs_experiment_arm",
        where: "experiment_arm_id IS NOT NULL"
      )

      index([:environment_id],
        name: "engine_runs_one_active_per_environment",
        unique: true,
        where: "state IN ('running', 'awaiting_input')",
        message: "this environment already has a run in progress"
      )
    end
  end

  state_machine do
    initial_states([:admitted])
    default_initial_state(:admitted)

    transitions do
      transition(:start, from: :admitted, to: :running)
      transition(:park, from: :running, to: :awaiting_input)
      transition(:resume, from: :awaiting_input, to: :running)
      transition(:complete, from: :running, to: :completed)
      # ⚠️ `:admitted` is a source: `:environment_conflict` is decided as
      # a run tries to start, so the loser was never `:running`. A closed cause set
      # with a member no transition can write would read as covered.
      transition(:fail, from: [:admitted, :running, :awaiting_input, :waiting], to: :failed)
      # Cancellable before it has ever executed.
      transition(:cancel, from: [:admitted, :running, :awaiting_input, :waiting], to: :cancelled)
      transition(:reroute, from: [:admitted, :running, :awaiting_input, :waiting], to: :cancelled)
      # The sweep's ending, from the same sources as `:fail`, but its own
      # transition: the cause is always `:stranded`, and an argument would let a
      # caller strand a run for some other reason.
      transition(:strand, from: [:admitted, :running, :awaiting_input, :waiting], to: :failed)
      # Only a parked run expires -- expiry is a gate's deadline passing
      # (`:gate_expired`), and a running run that overruns is a `:timeout`
      # failure instead.
      transition(:expire, from: :awaiting_input, to: :expired)
      # A flow run at a `wait` step (`agents/FR-464`): it holds no job and no
      # slot until a check finds its condition met.
      transition(:wait, from: :running, to: :waiting)
      transition(:wake, from: :waiting, to: :running)
    end
  end

  # The per-record sweeps over this resource. No trigger sets `where:`: each read
  # action already states its whole filter, and restating it here could drift.
  #
  # ⚠️ Every trigger's queue is `trigger_convergence`, configured in
  # `config/config.exs`: `AshOban.config/2` refuses to boot with a trigger whose
  # queue is unconfigured.
  #
  # ⚠️ Never `state: :paused`: that option is Oban Pro-only and raises at boot on
  # this umbrella's OSS `oban` (see `Axonn.Engine.Gate`'s `:expire` trigger).
  oban do
    # The tenant source shared by every trigger below, set once on the block.
    list_tenants(Axonn.Engine.Tenants.ListActive)

    triggers do
      trigger :abandoned do
        action(:cancel)
        read_action(:abandoned)

        # The run's thread was deleted, so there is no actor left. The cause tells
        # the reader this ending was that backstop, not a person's decision.
        action_input(%{terminal_cause: :cancelled_thread_deleted})

        actor_persister(:none)

        # Shared with the other triggers rather than this trigger's own `AshOban`
        # default queue (see `Axonn.Engine.Gate`'s `:expire` trigger).
        queue(:trigger_convergence)

        worker_module_name(Axonn.Engine.Run.AshOban.Worker.Abandoned)
        scheduler_module_name(Axonn.Engine.Run.AshOban.Scheduler.Abandoned)
      end

      # The sweep that ends a run nothing can advance -- no open gate, no live
      # stage, no sandbox, no terminal state -- with `:stranded`. No `where:`: the
      # `:stranded` read states the whole filter.
      trigger :stranded do
        action(:strand)
        read_action(:stranded)

        # No actor: nothing a person did ended this run. The `AshObanInteraction`
        # bypass above keeps this from filtering every run to nothing.
        actor_persister(:none)

        # The shared queue, for the same reason as the others.
        queue(:trigger_convergence)

        worker_module_name(Axonn.Engine.Run.AshOban.Worker.Stranded)
        scheduler_module_name(Axonn.Engine.Run.AshOban.Scheduler.Stranded)
      end

      # A stage whose lease nobody renewed is resumed from its
      # record, or, with its resumes spent, its run stranded. The read states
      # the whole filter, so no `where:`, as above.
      trigger :lapsed_stage do
        action(:settle_lapsed_stage)
        read_action(:lapsed_stages)

        # No actor: the process that held the lease has exited, and nothing a
        # person did is being acted on.
        actor_persister(:none)

        queue(:trigger_convergence)

        worker_module_name(Axonn.Engine.Run.AshOban.Worker.LapsedStage)
        scheduler_module_name(Axonn.Engine.Run.AshOban.Scheduler.LapsedStage)
      end
    end
  end

  preparations do
    prepare(Axonn.Engine.Tenants.OnlyWhileActive, on: [:read, :action])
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
  # `Axonn.Resource.Verifiers.TenantIsolation` refuses to compile a resource
  # that claims this and has no policy a reader can grade as saying it.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  effects do
    effect(:record_rerun,
      on: [:admit],
      run: Effects.RecordRerun,
      when: &Effects.RecordRerun.on_thread?/1
    )

    effect(:restore_run,
      on: [:fail, :strand],
      run: Effects.RestoreRun,
      when: &Effects.RestoreRun.restorable?/1
    )

    effect(:record_terminal_wall,
      on: @terminal_actions,
      run: Effects.RecordTerminalWall,
      payload: &Effects.RecordTerminalWall.payload/2,
      when: &Effects.RecordTerminalWall.wall?/1
    )
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended here by `Axonn.Resource.OperatorAccess`. The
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
    # `:admit_house` has no thread; `Axonn.Engine.Validations.RunHome` admits
    # it for an operator in their house tenant only, naming the pipeline.
    policy action_type(:create) do
      authorize_if(action(:admit_house))

      # `agents/FR-464`: a flow run belongs to the tenant that admits it.
      authorize_if(Axonn.Engine.Run.Checks.AdmitsOwnFlow)

      authorize_if(
        {Axonn.Scope.Checks.OwnsParent, parent: Axonn.Engine.Thread, attribute: :thread_id}
      )
    end

    # The platform's figures are for the platform admin,
    # whom the bypass above lets through. A tenant is refused rather than
    # shown its own slice: this is not a tenant screen.
    policy action(:performance) do
      forbid_if(always())
    end

    policy action_type(:read) do
      authorize_if({Axonn.Scope.Checks.Granted, grant: "runs:read"})
    end

    policy action(:request) do
      authorize_if({Axonn.Scope.Checks.Granted, grant: "runs:write"})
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

    attribute(:environment_id, :uuid, public?: true)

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
    attribute :current_stage, Axonn.Engine.Role do
      public?(true)
    end

    # Recorded, not inferred. A resumed or restarted run must be able
    # to say where it began, and reconstructing that from the stage rows
    # requires them all to still be there.
    attribute :starting_stage, Axonn.Engine.Role do
      allow_nil?(false)
      public?(true)
    end

    # Set when a role fails terminally; `nil` otherwise. Separate
    # from `current_stage` because a failed run's "where was it" and "where did
    # it break" are the same only by coincidence.
    attribute :failed_stage, Axonn.Engine.Role do
      public?(true)
    end

    # `agents/FR-335`: where the run started and what a failure restores.
    attribute(:start_commit_sha, :string, public?: true)
    attribute(:migrations_before, {:array, :integer}, public?: true)
    attribute(:restore, :map, public?: true)

    # The type carries a label and description for every cause, so the surfaces
    # that show a run's ending never humanize the atom.
    attribute :terminal_cause, Axonn.Engine.TerminalCause do
      public?(true)
    end

    # The environment sandbox this run attached to. A string rather
    # than a foreign key: the workspace hands out an opaque reference and a
    # run must stay inspectable after the sandbox it names is torn down.
    attribute(:sandbox_ref, :string, public?: true, constraints: [trim?: false])

    # Decides teardown versus leave-running at cancel. A run that
    # attached to someone else's sandbox must not destroy it on the way out.
    attribute :sandbox_provisioned_by_run?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # Whether this run is holding one of its tenant's concurrent-run slots.
    # Written by `:start` and `:resume`, cleared by
    # `Axonn.Engine.Changes.ReleaseTenantSlot` on every transition that stops
    # execution.
    #
    # ⚠️ Not inferable from `state`: the slot is reserved **before** the run starts,
    # in a separate statement, so an `:admitted` run can hold one. Inferring it would
    # leak the slot a crash in that window created.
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

    attribute :route, Axonn.Engine.RouteName do
      allow_nil?(false)
      public?(true)
    end

    # `agents/FR-393`: the declared name of the pipeline the run reads its
    # stages from. Stored as a name, never a module, and never reinterpreted.
    attribute :pipeline, Axonn.Engine.PipelineName do
      allow_nil?(false)
      public?(true)
      default(&Axonn.Engine.Pipelines.default/0)
    end

    attribute :route_decided_by, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Axonn.Engine.Routes.deciders())
    end

    attribute :route_reason, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: Axonn.Engine.Routes.reasons())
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
      constraints(one_of: Axonn.Engine.Routes.origins())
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
    # set, its full stream is read from `Axonn.Engine.RunArchive`.
    attribute(:events_archived_at, :utc_datetime_usec, public?: true)

    attribute(:released_at, :utc_datetime_usec, public?: true)

    attribute(:release_attempts, :integer, allow_nil?: false, default: 0, public?: true)

    attribute(:release_retry_at, :utc_datetime_usec, public?: true)

    attribute(:release_failure, :string, public?: true, constraints: [trim?: false])

    # What the briefing settled: business, category, audience, and any
    # assumption made when a question went unanswered. Nullable: an unsettled
    # briefing is a real state, which `briefed_at` below distinguishes.
    attribute(:brief, :map, public?: true)

    # When it settled.
    #
    # ⚠️ The ordering guarantee is graded against this column, not a stage
    # transition, so a run that bypassed the stage machinery still fails it.
    attribute(:briefed_at, :utc_datetime_usec, public?: true)

    attribute :render, :atom do
      description("How the application renders: `plain` (a website) or `live` (a web app).")
      public?(true)
      constraints(one_of: [:plain, :live])
    end

    attribute :clients, {:array, :atom} do
      description("The clients the person asked for; `web` is always one, and only it is built.")
      public?(true)
      allow_nil?(false)
      default([:web])
      constraints(items: [one_of: [:web, :mobile, :desktop]])
    end

    attribute :items, {:array, :string} do
      description("The catalog items the briefing chose.")
      public?(true)
      allow_nil?(false)
      default([])
    end

    # The planner's shape (`agents/FR-333`): the values it accepted, the
    # reason and the person's words, and what was outranked or dropped.
    attribute(:shape, :map, public?: true)

    # The design request the person held: the methods they
    # chose, how many designs, and the template an adapted start adapts,
    # as `%{"skills", "count", "template"}`. The job that spends it is pruned
    # after three days; this column lives as long as the run. Null means no
    # request was ever held, which readers answer as one design.
    attribute(:design_request, :map, public?: true)

    # The sentence this run came from, or nil for a run no sentence started.
    # A plain column rather than a `belongs_to`: nothing reads the message
    # through this record, and `Axonn.Engine.Changes.SettleMessage` settles it
    # by id.
    attribute(:message_id, :uuid, public?: true)

    # Who is running this run's stage, and until when. A run has at most one stage
    # in flight, so the lease is the run's, not the stage row's.
    #
    # ⚠️ The holder is `"<node>/<boot id>"` (`Axonn.Engine.StageRunner.holder/0`),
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
    # The plan revision this run works against (`agents/FR-268`): recorded
    # before the planner's `settle` stage settles. Nil is "no plan", which
    # every reader treats as such rather than as an error.
    belongs_to :project_plan, Axonn.Engine.ProjectPlan do
      allow_nil?(true)
      public?(true)
      attribute_writable?(true)
    end

    # `nil` on a house run (`agents/FR-398`).
    belongs_to :thread, Axonn.Engine.Thread do
      allow_nil?(true)
      public?(true)
      attribute_writable?(true)
    end

    # What this run's model calls consumed. Metering keeps the
    # run as an opaque `run_ref` string, not a foreign key, so the join is the
    # filter. Read only by the performance figures.
    has_many :consumption, Axonn.Engine.HostConsumption do
      no_attributes?(true)
      filter(expr(run_ref == type(parent(id), :string)))
    end

    has_many :stages, Axonn.Engine.Stage do
      destination_attribute(:run_id)
      public?(true)
    end

    # Read only by the `:stranded` read below: a filter cannot call a function,
    # so `exists(gates, ...)` needs the relationship on this side.
    has_many :gates, Axonn.Engine.Gate do
      destination_attribute(:run_id)
      public?(true)
    end

    # The run's latest question, in the order
    # `Axonn.Engine.Continuation` reads (`Gate :for_run`, `inserted_at`
    # ascending, then its last). The `:cut_short` sweep asks about this gate so
    # it selects exactly the runs `Continuation` continues.
    has_one :last_gate, Axonn.Engine.Gate do
      destination_attribute(:run_id)
      from_many?(true)
      sort(inserted_at: :desc)
      public?(true)
    end

    has_many :events, Axonn.Engine.RunEvent do
      destination_attribute(:run_id)
      public?(true)
      sort(seq: :asc)
    end

    has_many :artifacts, Axonn.Engine.Artifact do
      destination_attribute(:run_id)
    end
  end

  # ⚠️ **Every state transition below carries `Axonn.Resource.Changes.RequireState`
  # alongside `transition_state/1`, and none of them may drop it.**
  #
  # `AshStateMachine`'s guard does not settle a race (see `RequireState`): two
  # concurrent cancellations would both pass `transition_state` and each run a
  # full teardown.
  actions do
    action :performance, {:array, :map} do
      description("""
      Per group of the split, the runs created in
      `[from, to)`, how many completed, their terminal causes, tokens and cost
      per completed run, and failed chat turns. Rates of an empty group are
      nil, never 0.0. See `Axonn.Engine.Performance`.
      """)

      argument(:from, :utc_datetime_usec)
      argument(:to, :utc_datetime_usec)
      argument(:split, :atom, constraints: [one_of: Axonn.Engine.Performance.splits()])
      argument(:include_replays, :boolean, allow_nil?: false, default: false)
      argument(:pipeline, Axonn.Engine.PipelineName)

      run(Axonn.Engine.Performance.Runs)
    end

    read :read do
      description("Every run the caller's tenant can see.")
      primary?(true)
    end

    # What counts against a tenant's concurrent-run cap. A
    # run parked at a gate is deliberately **not** here -- see the attributes at
    # the top of this module.
    read :active do
      description("""
      Runs counting against a tenant's concurrent-run cap. A
      run parked at a gate is deliberately not here.
      """)

      filter(expr(state in ^@executing_states))
    end

    # What holds a thread's slot, which a parked run does. Separate from `:active`
    # because the two answer different questions.
    read :occupying_thread do
      description("""
      Runs holding a thread's slot, which a parked run does. Separate
      from `:active` because the two answer different questions, and one action
      answering both is how they came to disagree.
      """)

      filter(expr(state in ^@thread_slot_states))
    end

    read :for_thread do
      description("""
      Every run of one thread, oldest first.
      """)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id)))
      prepare(build(sort: [id: :asc]))
    end

    # For every caller that only wants to know *what state the thread is in*.
    # Asking `:for_thread` and taking the last row would load every run of the
    # conversation, and in the transcript's case every run's events with it, to
    # read one field off one of them.
    #
    # ⚠️ The `sort` is the action: `limit(1)` without one has several answers.
    # `id` alone orders: a `uuid_v7_primary_key` is time-ordered.
    read :latest_for_thread do
      description("""
      The newest run of one thread, and nothing else. This is what a status probe
      asks: whether a run is in flight, what the rail should show, which run the
      transcript is following.
      """)

      get?(true)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(thread_id == ^arg(:thread_id)))
      prepare(build(sort: [id: :desc], limit: 1))
    end

    # `:latest_for_thread` over many threads in one statement, for the rail,
    # rather than once per conversation of every project. `DISTINCT ON
    # (thread_id)` keeps the first row of each thread under `distinct_sort`, the
    # same order and tiebreaker as the single-thread read, so the two cannot
    # disagree about which run is the newest.
    read :latest_for_threads do
      description("""
      The newest run of each of the given threads, one row per thread that has a
      run. A thread with none has no row. What a surface showing many
      conversations' status chips at once asks.
      """)

      argument :thread_ids, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(expr(thread_id in ^arg(:thread_ids)))
      prepare(build(distinct: [:thread_id], distinct_sort: [id: :desc]))
    end

    # Everything a sweep must still consider.
    #
    # ⚠️ A third list on purpose: a run admitted and never started is in
    # neither `executing_states/0` nor `thread_slot_states/0`, and must go too.
    read :children do
      description("The runs a flow run's `flow` steps started, oldest first.")

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(parent_run_id == ^arg(:run_id)))
      prepare(build(sort: [id: :asc]))
    end

    read :live do
      description("""
      Everything a sweep must still consider. A third list
      rather than a reuse of the executing or thread-slot states, and not an
      oversight: a run admitted and never started is in neither, so reusing either
      would leave exactly the runs that never got a chance to execute executing
      later.
      """)

      filter(expr(state not in ^@terminal_states))
      prepare(build(sort: [id: :asc]))
    end

    # The backstop for a deleted thread. `Axonn.Engine.Changes.CancelThreadRuns` is
    # the fast path; this finds what it missed (a node that died mid-hook, or a
    # run admitted in the window before the hook ran).
    read :abandoned do
      description("""
      Runs left behind on a deleted thread. The backstop behind the hook
      that cancels them, finding what a node dying mid-hook, or a run admitted in
      the window after the delete committed, left over.
      """)

      filter(expr(state not in ^@terminal_states and thread.state == :deleted))

      # One tenant's runs per pass, for `:stranded`'s reason below.
      prepare(Axonn.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger below streams
      # this action with `Ash.stream!/2`, which requires keyset pagination.
      pagination(keyset?: true, required?: false)
    end

    # Compaction's work list (`agents/FR-431`): finished runs, not yet archived,
    # whose thread has been idle since the cutoff. Idle is no run started or
    # ended, no message and no gate decided after it, and no run in flight.
    read :compactable do
      description("""
      Finished, unarchived runs whose thread has been idle since `idle_since`,
      for `Axonn.Engine.Workers.CompactRunHistoryWorker`.
      """)

      argument :idle_since, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(
        expr(
          state in ^@terminal_states and is_nil(events_archived_at) and
            terminated_at < ^arg(:idle_since) and
            not exists(thread.runs.gates, decided_at >= ^arg(:idle_since)) and
            not exists(
              Axonn.Engine.Message,
              thread_id == parent(thread_id) and inserted_at >= ^arg(:idle_since)
            )
        )
      )

      prepare({Axonn.Engine.Run.Preparations.IdleThread, terminal_states: @terminal_states})
      pagination(keyset?: true, required?: false)
    end

    # The retention sweep's work list: a system read outside a tenant context,
    # taking the cutoff as an argument rather than computing it inside.
    read :with_expired_capture do
      description("""
      Runs whose kept raw stream is older than the cutoff, for the retention
      sweep to delete. Ages on creation, its id, rather than `terminated_at`: the
      file is written while the run is in flight, and a run that never reached a
      terminal state would otherwise keep its stream forever -- the one case the
      sweep exists to catch.
      """)

      argument :captured_before, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(expr(capture_raw_stream? == true))
      prepare({Axonn.Engine.Run.Preparations.CreatedBefore, argument: :captured_before})
    end

    # A tenant's runs admitted and waiting for capacity, in
    # the order they were admitted. `Axonn.Engine.Admission` picks from this,
    # and the sort is load-bearing -- the ring chooses a *thread*, and the run
    # it then takes is that thread's oldest.
    read :waiting_for_tenant do
      description("""
      A tenant's admitted runs waiting for capacity, in admission order. The sort is load-bearing: the ring picks a thread, and the run it
      then takes is that thread's oldest.
      """)

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and state == :admitted))
      prepare(build(sort: [id: :asc]))
    end

    # What the tenant's counter is checked against. See `holds_tenant_slot?`.
    read :slot_holders do
      description("""
      The runs a tenant's counter is checked against.
      """)

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and holds_tenant_slot? == true))
    end

    # The sweep's work list, and the definition of stranded: one filter that the
    # trigger, the index and the tests share.
    #
    # ⚠️ Not a loosening of `:abandoned` above, which asks whether the thread was
    # deleted: a run stranded on a LIVE thread is invisible to it.
    read :stranded do
      description("""
      Runs nothing can advance: a non-terminal state, no gate still open, no
      stage still running, no sandbox attached, and no movement since
      `stale_before`. The read is the definition -- a run it does not return is
      a run the platform considers healthy. A run whose gate is cancelled
      matches it: without this read it sits in `:awaiting_input` across
      reloads, with the studio reporting work in progress.
      """)

      # Pinned as an argument so one scan judges every row against ONE bound. The
      # default lets the trigger, which has no caller, supply it itself.
      argument :stale_before, :utc_datetime_usec do
        allow_nil?(false)
        default(&Axonn.Engine.Run.default_stale_before/0)
      end

      # Pinned like `stale_before`, so one scan judges every row by one bound.
      argument :resume_allowance, :integer do
        allow_nil?(false)
        default(&Axonn.Engine.Changes.SettleLapsedStage.resume_allowance/0)
      end

      # ⚠️ `updated_at`: every transition and write advances it, so a slow
      # but moving run is never stale.
      #
      # Each hold is a real holder: an open gate, an open stage (unless its lease
      # lapsed with no resumes left; an open stage with no lease still holds), an
      # attached `sandbox_ref`, or a recent `RunEvent` row, which is how a streaming
      # design fan-out moves.
      #
      # ⚠️ The states are named, not "not terminal": PostgreSQL cannot prove
      # the two equal, so only the named list uses `engine_runs_stranded_sweep`.
      filter(
        expr(
          state in [:admitted, :running, :awaiting_input] and
            updated_at < ^arg(:stale_before) and
            not exists(gates, state == :open) and
            not (exists(stages, is_nil(finished_at)) and
                   not (not is_nil(stage_lease_holder) and stage_lease_expires_at < now() and
                          stage_resumes >= ^arg(:resume_allowance))) and
            not exists(events, inserted_at >= ^arg(:stale_before))
        )
      )

      prepare(build(sort: [updated_at: :asc]))
      prepare(Axonn.Engine.Run.Preparations.NoSandboxHeld)

      # ⚠️ The trigger fans out per tenant and `gates` is tenant-filtered
      # inside each pass; the runs must be too, or another tenant's pass reads
      # this run's open gate as absent. See the module.
      prepare(Axonn.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger streams this
      # action with `Ash.stream!/2`, which requires keyset pagination.
      pagination(keyset?: true, required?: false)
    end

    # The partial index `engine_runs_stage_lease` serves the
    # expiry.
    read :lapsed_stages do
      description("""
      Running runs whose stage lease ran out unrenewed: the process running
      the stage is gone. `:settle_lapsed_stage` resumes the stage or, with
      the resumes spent, strands the run.
      """)

      filter(
        expr(
          state == :running and not is_nil(stage_lease_holder) and
            stage_lease_expires_at < now()
        )
      )

      # The trigger fans out per tenant; see `:stranded`.
      prepare(Axonn.Engine.Run.Preparations.OnlyThePassTenant)

      # The `AshOban` trigger streams this action, which requires keyset
      # pagination.
      pagination(keyset?: true, required?: false)
    end

    read :lacking_fact_artifacts do
      description("""
      Runs after `after_id`, by id, holding a brief, shape, design request or
      plan revision in a column with no artifact of its type (`agents/FR-435`).
      """)

      argument(:after_id, :uuid)
      argument(:limit, :integer, default: 5_000)

      filter(
        expr(
          (is_nil(^arg(:after_id)) or id > ^arg(:after_id)) and
            ((not is_nil(brief) and
                not exists(
                  Axonn.Engine.Artifact,
                  run_id == parent(id) and type == :settled_brief
                )) or
               (not is_nil(shape) and
                  not exists(Axonn.Engine.Artifact, run_id == parent(id) and type == :shape)) or
               (not is_nil(design_request) and
                  not exists(
                    Axonn.Engine.Artifact,
                    run_id == parent(id) and type == :design_request
                  )) or
               (not is_nil(project_plan_id) and
                  not exists(
                    Axonn.Engine.Artifact,
                    run_id == parent(id) and type == :product_plan
                  )))
        )
      )

      prepare(fn query, _context ->
        query
        |> Ash.Query.sort(id: :asc)
        |> Ash.Query.limit(query.arguments[:limit] || 5_000)
      end)
    end

    read :holding_environment_columns do
      description("""
      Runs after `after_id`, by id, holding an environment or a sandbox in
      their columns, for the attachment backfill (`agents/FR-435`).
      """)

      argument(:after_id, :uuid)
      argument(:limit, :integer, default: 5_000)

      filter(
        expr(
          (is_nil(^arg(:after_id)) or id > ^arg(:after_id)) and
            (not is_nil(environment_id) or not is_nil(sandbox_ref))
        )
      )

      prepare(fn query, _context ->
        query
        |> Ash.Query.sort(id: :asc)
        |> Ash.Query.limit(query.arguments[:limit] || 5_000)
      end)
    end

    # Admitted and waiting for capacity. Holds no queue slot, which is
    # why `:admitted` is outside the partial index above.
    create :admit do
      description("""
      Admits a run and leaves it waiting for capacity. It holds no queue
      slot yet, which is why `:admitted` sits outside the partial index.
      """)

      accept([
        :tenant_id,
        :thread_id,
        :project_id,
        :instruction,
        :starting_stage,
        :scope_snapshot,
        :message_id,
        :route,
        :route_decided_by,
        :route_reason,
        :route_facts,
        :origin,
        :experiment_arm_id,
        :pipeline,
        :executor_mode
      ])

      argument(:environment_id, :uuid)
      argument(:sandbox_ref, :string, constraints: [trim?: false])
      argument(:sandbox_provisioned_by_run?, :boolean)
      argument(:project_plan_id, :uuid)

      argument :budget_usd, :decimal do
        allow_nil?(true)
        constraints(min: 0)
      end

      change(Axonn.Engine.Changes.SettlePipeline)
      change(Axonn.Engine.Changes.SettleRoute)
      change(Axonn.Engine.Changes.SettleBudget)
      validate(Axonn.Engine.Validations.RunHome)
      validate(Axonn.Engine.Validations.ExecutorMode)

      validate(
        {Axonn.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      # An operator admits runs in its house tenant only.
      validate({Axonn.Resource.Validations.HouseWorkOnly, field: :tenant_id})

      change(set_new_attribute(:admitted_at, &Axonn.Engine.Clock.now/0))
      change(Axonn.Engine.Changes.CaptureFromTenantDefault)
      change({Axonn.Engine.Changes.SettleMessage, fate: :started})
      change(Axonn.Engine.Changes.RecordSupplied)

      change({Axonn.Engine.Changes.RecordRunArtifact, type: :product_plan},
        where: [present(:project_plan_id)]
      )

      change(Axonn.Engine.Changes.ReserveEnvironment)
      change(Axonn.Engine.Run.Changes.OpenTraceRoot)
    end

    create :request do
      description("""
      Starts a run on a thread with an instruction: reads the thread, routes,
      admits and enqueues the first stage (`api/FR-002`). Studio and the API
      both start runs here.
      """)

      accept([])
      transaction?(false)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      argument :instruction, :string do
        allow_nil?(false)
        constraints(trim?: true, allow_empty?: false)
      end

      argument :pipeline, :atom do
        allow_nil?(true)
      end

      change(set_attribute(:thread_id, arg(:thread_id)))
      change(set_attribute(:instruction, arg(:instruction)))
      change(set_attribute(:tenant_id, context(:tenant_id)))
      manual(Axonn.Engine.Run.Request)
    end

    create :admit_house do
      description("""
      Admits a run of a pipeline with no conversation, with no thread or
      project, for an operator in their house tenant (`agents/FR-398`).
      """)

      accept([:tenant_id, :instruction, :pipeline, :route, :starting_stage, :scope_snapshot])

      change(Axonn.Engine.Changes.SettlePipeline)
      change(Axonn.Engine.Changes.SettleRoute)
      change(Axonn.Engine.Changes.SettleBudget)
      validate({Axonn.Engine.Validations.RunHome, house?: true})

      validate(
        {Axonn.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      change(set_attribute(:origin, :house))
      change(set_new_attribute(:admitted_at, &Axonn.Engine.Clock.now/0))
      change(Axonn.Engine.Run.Changes.OpenTraceRoot)
    end

    create :admit_flow do
      description("""
      Admits a run of a flow, a pipeline with no conversation, with its
      input, in the caller's tenant (`agents/FR-464`). A `flow` step admits
      its child here with `parent_run_id` and `parent_policy`.
      """)

      accept([
        :tenant_id,
        :instruction,
        :pipeline,
        :route,
        :starting_stage,
        :scope_snapshot,
        :input,
        :parent_run_id,
        :parent_policy
      ])

      change(Axonn.Engine.Run.Changes.SettleFlow)
      change(Axonn.Engine.Changes.SettlePipeline)
      change(Axonn.Engine.Changes.SettleRoute)
      change(Axonn.Engine.Changes.SettleBudget)
      validate({Axonn.Engine.Validations.RunHome, flow?: true})

      validate(
        {Axonn.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      change(set_attribute(:origin, :flow))
      change(Axonn.Engine.Run.Changes.OpenTraceRoot)
      change(set_new_attribute(:admitted_at, &Axonn.Engine.Clock.now/0))
    end

    update :wait do
      description("""
      Parks a flow run at a `wait` step and releases its tenant slot. The
      step's checks are scheduled jobs; none holds a slot (`agents/FR-464`).
      """)

      require_atomic?(false)
      argument(:current_stage, Axonn.Engine.Role)
      change({Axonn.Resource.Changes.RequireState, state: :running})
      change(transition_state(:waiting))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || current_stage)))
      change(Axonn.Engine.Changes.ReleaseTenantSlot)
    end

    update :wake do
      description("""
      Returns a waiting flow run to running once its wait is over, holding a
      tenant slot again if its pipeline takes one.
      """)

      require_atomic?(false)
      change({Axonn.Resource.Changes.RequireState, state: :waiting})
      change(transition_state(:running))
      change(Axonn.Engine.Changes.HoldTenantSlot)
    end

    update :start do
      description("""
      Starts an admitted run at its first role. The tenant slot was taken before
      this action ran; recording here that this run is the one holding it is what
      makes the counter reconcilable.
      """)

      require_atomic?(false)
      change({Axonn.Resource.Changes.RequireState, state: :admitted})
      argument(:current_stage, Axonn.Engine.Role)

      change(transition_state(:running))
      change(set_new_attribute(:started_at, &Axonn.Engine.Clock.now/0))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || starting_stage)))
      # The slot itself was taken before this action ran -- see
      # `Axonn.Engine.Admission` -- and this records that this run is the one
      # holding it, which is what makes the counter reconcilable.
      change(Axonn.Engine.Changes.HoldTenantSlot)
      change(Axonn.Engine.Changes.HoldEnvironment)
    end

    # ⚠️ Parking **releases** the tenant slot: a suspended run does not count
    # against the cap, which is why `executing_states/0` is `[:running]` alone.
    # `:resume` takes one back.
    update :park do
      description("""
      Suspends a run at a gate and releases its tenant slot. A suspended
      run does not count against the cap, which is why `:resume` has to
      take one back.
      """)

      require_atomic?(false)
      change({Axonn.Resource.Changes.RequireState, state: :running})
      change(transition_state(:awaiting_input))
      change(Axonn.Engine.Changes.ReleaseTenantSlot)
    end

    update :resume do
      description("""
      Returns a parked run to running and takes its tenant slot back.
      """)

      require_atomic?(false)
      change({Axonn.Resource.Changes.RequireState, state: :awaiting_input})

      # A run resumed from a gate resumes **at the stage following** it, so where
      # it resumes is an input. `nil` carries on where it was parked.
      argument(:current_stage, Axonn.Engine.Role)

      change(transition_state(:running))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || current_stage)))
      # Taken back by `Axonn.Engine.Admission.occupy/2` before this ran, and
      # **not** subject to the cap -- see that function on why a person's
      # decision is not queued behind another thread's volume.
      change(Axonn.Engine.Changes.HoldTenantSlot)
    end

    update :complete do
      description("""
      The successful end. Clears the current stage, stamps the
      termination, writes the terminal event inside this transaction, and releases
      the tenant slot.
      """)

      require_atomic?(false)

      # What the harness said about the ending, for the terminal event to carry.
      # `nil` when the platform decided the ending itself. Not stored on the row.
      argument :harness, :map do
        allow_nil?(true)
      end

      change({Axonn.Resource.Changes.RequireState, state: :running})
      change(transition_state(:completed))
      change(set_attribute(:terminal_cause, :ok))
      change(set_attribute(:current_stage, nil))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
    end

    update :fail do
      description("""
      The failed end, carrying a required cause from a closed set. The
      cause is not defaulted: a default would be a generic error wearing a closed
      set's clothes, which is what `FR-081` rules out. Reachable from admitted,
      running, or awaiting input.
      """)

      require_atomic?(false)

      # Required, and not defaulted: a default would be a generic error wearing a
      # closed set's clothes.
      argument :terminal_cause, Axonn.Engine.TerminalCause do
        allow_nil?(false)
      end

      argument(:failed_stage, Axonn.Engine.Role)

      # What the harness said about the ending, for the terminal event to carry.
      # `nil` when the platform decided the ending itself. Not stored on the row.
      argument :harness, :map do
        allow_nil?(true)
      end

      # What the platform knew about the failure, for the terminal event and the
      # wall to carry. Not stored on the row.
      argument :detail, :map do
        allow_nil?(true)
      end

      # ⚠️ `Ash.Type.Enum` has no `one_of`, so the one value `:fail` does not take
      # is refused here. See the validation's moduledoc.
      validate(Axonn.Engine.Run.Validations.NotASuccess)

      change(
        {Axonn.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:failed))
      change(atomic_update(:terminal_cause, expr(^arg(:terminal_cause))))
      change(atomic_update(:failed_stage, expr(^arg(:failed_stage) || current_stage)))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
    end

    update :cancel do
      description("""
      The cancelled end, carrying which of the three cancellations it
      was: by a person, by the tenant going inactive, or by the thread being
      deleted. Reachable from admitted, running, or awaiting input.
      """)

      require_atomic?(false)

      argument :terminal_cause, Axonn.Engine.TerminalCause do
        allow_nil?(false)
      end

      # The three cancellations are derived from the vocabulary. See the
      # validation's moduledoc.
      validate(Axonn.Engine.Run.Validations.OnlyACancellation)

      change(
        {Axonn.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:cancelled))
      change(atomic_update(:terminal_cause, expr(^arg(:terminal_cause))))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
    end

    update :reroute do
      description("""
      Stops a quick change the person asked to plan fully
      (`studio/FR-286`), through the cancel path, with cause `rerouted`.
      The run for the same sentence on `app_feature` is started by the caller.
      """)

      require_atomic?(false)

      change(
        {Axonn.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:cancelled))
      change(set_attribute(:terminal_cause, :rerouted))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
    end

    # The sweep's write, paired with the read above: `:stranded` says which rows,
    # this says what happens to them.
    #
    # ⚠️ `RequireState` settles the window between the sweep's read and this
    # update, in which a gate is answered, a stage ends or a cancel arrives.
    update :strand do
      description("""
      The swept end: a run in a non-terminal state that nothing could advance
      any longer, ended by the platform rather than by anything that happened
      to the work. The cause is fixed at `:stranded` and is not an argument --
      a caller choosing it could strand a run for a reason the sweep never
      observed.
      """)

      require_atomic?(false)

      change(
        {Axonn.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:failed))
      change(set_attribute(:terminal_cause, :stranded))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
      change(Axonn.Engine.Changes.LogStrand)
    end

    # See `Axonn.Engine.Changes.SettleLapsedStage`, which
    # repeats `:lapsed_stages`' lapse in the update's own filter.
    update :settle_lapsed_stage do
      description("""
      Settles a lapsed stage lease: resumes the stage from its record under a
      new start job, or strands the run once its resumes are spent.
      """)

      require_atomic?(false)

      change({Axonn.Resource.Changes.RequireState, state: :running})
      change(Axonn.Engine.Changes.SettleLapsedStage)
    end

    # One call's reservation against the run's budget (`metering/FR-034`).
    # The fit is the update's own expression, so concurrent reservations are
    # serialised by the row and never pass the budget together; a reservation
    # that does not fit updates nothing and refuses with `StaleRecord`.
    update :reserve_spend do
      description("Reserves one call's ceiling against the run's budget, if it fits.")
      require_atomic?(true)
      accept([])

      argument :stage_id, :uuid do
        allow_nil?(false)
      end

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(Axonn.Engine.Changes.FitBudget)
    end

    # Replaces a call's reservation with what it cost.
    update :settle_spend do
      description("Releases a call's reservation and adds what it actually cost.")
      require_atomic?(true)
      accept([])

      argument :stage_id, :uuid do
        allow_nil?(false)
      end

      argument :reserved_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :actual_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(
        atomic_update(
          :reserved_usd,
          expr(
            if reserved_usd - ^arg(:reserved_usd) < 0 do
              0
            else
              reserved_usd - ^arg(:reserved_usd)
            end
          )
        )
      )

      change(atomic_update(:spent_usd, expr(spent_usd + ^arg(:actual_usd))))
    end

    # Raises the spend to the ledger's figure when the ledger reports more
    # than the settled calls (`metering/FR-035`). Never lowers it.
    update :correct_spend do
      description("Raises the run's spend to what the ledger counts, when that is more.")
      require_atomic?(true)
      accept([])

      argument :spent_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(
        atomic_update(
          :spent_usd,
          expr(if spent_usd < ^arg(:spent_usd), do: ^arg(:spent_usd), else: spent_usd)
        )
      )
    end

    # A lift (`metering/FR-037`): the budget rises and the spend
    # authorisation that records who allowed it is written in the same
    # transaction.
    update :raise_budget do
      description("Raises the run's budget and records who authorised it.")
      require_atomic?(false)
      accept([])

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :lifted_by, :atom do
        allow_nil?(false)
        constraints(one_of: [:person, :operator, :upgrade, :renewal, :purchase])
      end

      argument :reason, :string do
        allow_nil?(true)
      end

      argument :actor_ref, :string do
        allow_nil?(true)
      end

      change(atomic_update(:budget_usd, expr(budget_usd + ^arg(:amount_usd))))
      change(Axonn.Engine.Changes.RecordSpendAuthorization)
    end

    update :expire do
      description("""
      The expired end: a run awaiting input whose gate deadline passed.
      Reachable from no other state.
      """)

      require_atomic?(false)
      change({Axonn.Resource.Changes.RequireState, state: :awaiting_input})
      change(transition_state(:expired))
      change(set_attribute(:terminal_cause, :gate_expired))
      change(set_attribute(:terminated_at, &Axonn.Engine.Clock.now/0))
    end

    # The run moves to the next role. Not a state-machine
    # transition -- the run was `:running` before the handoff and is `:running`
    # after it, and a state per role would make `state` answer two questions.
    #
    # ⚠️ `RequireState` even though nothing transitions: a run cancelled after
    # its stage closed must not be advanced into a stage it will never run.
    update :advance do
      description("""
      Moves the run to the next role. Not a state transition,
      because the run is `:running` before the handoff and after it, and a state per
      role would make `state` answer two questions. The state guard still matters: a
      run cancelled during the handoff must not be advanced onto a stage it will
      never execute.
      """)

      require_atomic?(false)

      argument :current_stage, Axonn.Engine.Role do
        allow_nil?(false)
      end

      change({Axonn.Resource.Changes.RequireState, state: :running})
      change(atomic_update(:current_stage, expr(^arg(:current_stage))))

      # Resumes are counted per stage: the next stage starts
      # with its whole allowance. Atomic, because the loaded run may say 0.
      change(atomic_update(:stage_resumes, expr(0)))
    end

    # The writes of the stage lease. System
    # actions, called with `authorize?: false` by `Axonn.Engine.StageRunner`
    # and `Axonn.Engine.StageLeases`, outside any tenant context.
    #
    # ⚠️ The take is ONE conditional UPDATE with the filter in its own `WHERE`, so
    # two holders racing for one run cannot both match. A refusal
    # (`Ash.Error.Changes.StaleRecord`) means a live lease exists.
    update :take_stage_lease do
      description("""
      Takes the run's stage lease for `holder`. Refused while
      another lease is live; a lease past its expiry is free to take.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(
        filter(
          expr(
            state == :running and
              (is_nil(stage_lease_holder) or stage_lease_expires_at < now())
          )
        )
      )

      change(set_attribute(:stage_lease_holder, arg(:holder)))
      change(set_attribute(:stage_lease_expires_at, &__MODULE__.stage_lease_expiry/0))
    end

    update :hold_stage_lease do
      description("""
      Records `holder`'s lease on the run until `expires_at`, as the stage's
      `:hold_lease` writes it.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      argument :expires_at, :utc_datetime_usec do
        allow_nil?(false)
      end

      change(set_attribute(:stage_lease_holder, arg(:holder)))
      change(set_attribute(:stage_lease_expires_at, arg(:expires_at)))
    end

    # ⚠️ Filtered on the holder, so a renewal by anyone else changes nothing,
    # and a lease the lapsed sweep already cleared stays cleared.
    update :renew_stage_lease do
      description("""
      Moves `holder`'s lease on the run forward by one window. Changes nothing
      for a run whose lease another holder has, or nobody has.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(filter(expr(stage_lease_holder == ^arg(:holder))))
      change(set_attribute(:stage_lease_expires_at, &__MODULE__.stage_lease_expiry/0))
    end

    # A node shutting down cannot finish its stages, and a lease left to run
    # out its window only delays their resume. Ending it now keeps the holder,
    # so the lapsed-stage sweep finds it at once.
    update :expire_stage_lease do
      description("""
      Ends `holder`'s lease on the run now, leaving the holder for the
      lapsed-stage sweep. A node's lease keeper calls it as the node stops.
      """)

      argument :holder, :string do
        allow_nil?(false)
      end

      change(filter(expr(stage_lease_holder == ^arg(:holder))))
      change(atomic_update(:stage_lease_expires_at, expr(now())))
    end

    # No holder argument: the callers that must not release another holder's
    # lease filter the query they update (`StageRunner`), and the terminal
    # tail clears whatever lease an ending run held.
    update :release_stage_lease do
      description("""
      Clears the run's stage lease. The stage task calls it as it ends.
      """)

      change(set_attribute(:stage_lease_holder, nil))
      change(set_attribute(:stage_lease_expires_at, nil))
    end

    # ⚠️ No state guard: a product records facts while the run is parked at a
    # gate, and after it ends.
    update :record_artifact do
      description("""
      Records `content` as the run's newest `type` artifact; refuses a type
      neither the run's pipeline nor the engine declares (`agents/FR-540`).
      """)

      require_atomic?(false)

      argument :type, :atom do
        allow_nil?(false)
      end

      argument :content, :map do
        allow_nil?(false)
      end

      validate({Axonn.Engine.Validations.DeclaredFact, kind: :artifact})
      change(Axonn.Engine.Changes.RecordRunArtifact)
    end

    update :record_attachment do
      description("""
      Records `value` under `key` on the run's hosting attachment; refuses a
      key the attachment does not declare (`agents/FR-540`).
      """)

      require_atomic?(false)

      argument :key, :atom do
        allow_nil?(false)
      end

      argument :value, :map do
        allow_nil?(false)
      end

      validate({Axonn.Engine.Validations.DeclaredFact, kind: :attachment})
      change({Axonn.Engine.Changes.RecordOnAttachment, fact: :given})
    end

    # The environment's sandbox this run is working in.
    #
    # ⚠️ Both attributes together: `sandbox_provisioned_by_run?` decides whether
    # cancelling destroys the sandbox, and without it one leaks.
    update :attach_sandbox do
      description("""
      Records the environment's sandbox this run works in.
      Writes `sandbox_provisioned_by_run?` in the same call, always: that flag
      decides whether cancellation destroys the sandbox, so a
      `sandbox_ref` written without it leaves a sandbox this run created running
      after the run is gone.
      """)

      require_atomic?(false)

      argument :sandbox_ref, :string do
        allow_nil?(false)
        constraints(trim?: false, min_length: 1)
      end

      argument :provisioned_by_run?, :boolean do
        allow_nil?(false)
      end

      change({Axonn.Resource.Changes.RequireState, state: :running})
      change({Axonn.Engine.Changes.RecordOnAttachment, fact: :sandbox})
    end

    # What the briefing settled, and when.
    #
    # ⚠️ No state guard: the person's answer arrives while the run is parked at a
    # gate, `:awaiting_input`.
    update :settle_brief do
      description("""
      Records what the briefing settled as the run's `settled_brief` artifact,
      whose recording time is the run's `briefed_at` (`agents/briefing`).
      """)

      require_atomic?(false)

      argument :brief, :map do
        allow_nil?(false)
      end

      argument :render, :atom do
        constraints(one_of: [:plain, :live])
      end

      argument :clients, {:array, :atom} do
        constraints(items: [one_of: [:web, :mobile, :desktop]])
      end

      argument(:items, {:array, :string})

      # The planner's shape; a later settle without one keeps it.
      argument(:shape, :map)

      change(Axonn.Engine.Changes.RecordBuild)
      change({Axonn.Engine.Changes.RecordRunArtifact, type: :settled_brief})

      change({Axonn.Engine.Changes.RecordRunArtifact, type: :shape},
        where: [present(:shape)]
      )
    end

    update :record_escalation do
      description("""
      Replaces the run's route facts: the switches read at start, and the
      escalations recorded since (`agents/FR-289`).
      """)

      argument :route_facts, :map do
        allow_nil?(false)
      end

      change(set_attribute(:route_facts, arg(:route_facts)))
    end

    update :record_start do
      description("""
      Records the workspace head and the applied migrations when the run's
      first coder stage starts (`agents/FR-335`).
      """)

      argument :commit_sha, :string do
        allow_nil?(false)
      end

      argument :migrations_before, {:array, :integer} do
        allow_nil?(false)
      end

      require_atomic?(false)

      change({Axonn.Engine.Changes.RecordOnAttachment, fact: :start})
    end

    update :settle_items do
      description(
        "Replaces the run's catalog items with the plan's settled list (`design/FR-351`)."
      )

      require_atomic?(false)

      argument :items, {:array, :string} do
        allow_nil?(false)
      end

      change({Axonn.Engine.Changes.RecordRunArtifact, type: :settled_brief})
    end

    update :record_restore do
      description("Records what restoring a failed run did (`agents/FR-335`).")

      argument :restore, :map do
        allow_nil?(false)
      end

      require_atomic?(false)
      change({Axonn.Engine.Changes.RecordOnAttachment, fact: :restore})
    end

    update :work_against_plan do
      description("""
      Records the project-plan revision the run works against
      (`agents/FR-268`). Written by the planner's `settle` pass; a later
      revision replaces it.
      """)

      argument :project_plan_id, :uuid do
        allow_nil?(false)
      end

      change({Axonn.Engine.Changes.RecordRunArtifact, type: :product_plan})
    end

    # Records the held design request on the run before its
    # job is enqueued. A second hold overwrites the first.
    update :hold_design_request do
      description("""
      Records the design request a run holds -- methods, count and template
      -- so readers read it from the run, never from the job
      that spends it.
      """)

      require_atomic?(false)
      argument(:design_request, :map)
      change({Axonn.Engine.Changes.RecordRunArtifact, type: :design_request})
    end

    # Records that everything this run held has been let go.
    #
    # ⚠️ Not a transition: the state is terminal already, and release is
    # bookkeeping alongside the end, not a fifth end.
    #
    # ⚠️ No guard against a second call: every release step tolerates absence,
    # and a guard would give the release retry a way to fail.
    update :release do
      description("""
      Records that everything the run held has been let go. Not a state
      transition: the run's state is already terminal and must not change again, and
      a fifth state meaning "cancelled and tidied up" would make every reader of
      `state` ask two questions to answer one. Safe to call twice, deliberately,
      because every release step tolerates absence and a guard here would give the
      retry a way to fail.
      """)

      accept([])

      # `ReleaseHeldResources` is `{:not_atomic, ...}`, so this action falls back to
      # the non-atomic executor, as `:cancel` does.
      require_atomic?(false)

      # The one thing that is guarded. Releasing a run that is still live would
      # destroy the sandbox out from under a running stage, and the caller that
      # did it would see success.
      validate(attribute_in(:state, @terminal_states),
        message: "a run releases its resources only after it has ended"
      )

      change(Axonn.Engine.Changes.ReleaseHeldResources)
    end

    update :note_events_archived do
      description("""
      Records that this run's events were archived and compacted. Not part of
      the domain's public interface.
      """)

      accept([])
      change(set_attribute(:events_archived_at, &Axonn.Engine.Clock.now/0))
    end
  end

  # The terminal tail: what every ending does, stated once, so a new ending
  # cannot forget a line and leak a slot or a lease.
  #
  # ⚠️ Order is behaviour: after each action's own changes, in this order,
  # the terminal event, the slot, the invocation, the directives.
  #
  # ⚠️ `ReleaseHeldResources` runs last, for `:cancel`, `:reroute` and
  # `:strand` only, `after_transaction`: it lets go of queued jobs, agent
  # processes, the open gate and the sandbox, and cannot fail the transition.
  #
  # ⚠️ `tail_of:` keeps every other update atomic; see `TerminalTail`.
  changes do
    change({Axonn.Engine.Changes.EmitTerminalEvent, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Axonn.Engine.Changes.ReleaseTenantSlot, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Axonn.Engine.Changes.ReapInvocation, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Axonn.Engine.Changes.AbandonDirectives, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Axonn.Engine.Changes.ReleaseHeldResources, tail_of: [:cancel, :reroute, :strand]},
      where: [action_is([:cancel, :reroute, :strand])]
    )

    # A run that ends for any reason holds no stage lease, so
    # no sweep can resume a terminal run.
    change(Axonn.Engine.Changes.ReleaseStageLease, where: [action_is(@terminal_actions)])

    change({Axonn.Engine.Changes.LeaveEnvironment, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    # `agents/FR-468`: a child's ending signals its parent, and a parent that
    # stops for good stops its `:cancel` children, both after the commit.
    change({Axonn.Engine.Run.Changes.NotifyParent, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change(
      {Axonn.Engine.Run.Changes.CancelChildren, tail_of: [:fail, :cancel, :reroute, :strand]},
      where: [action_is([:fail, :cancel, :reroute, :strand])]
    )
  end

  validations do
    validate(
      {Axonn.Engine.Validations.DeclaredBy,
       fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]},
      on: [:update]
    )
  end

  aggregates do
    first :product_plan_ref, :artifacts, :ref do
      description("The plan revision the run works against, in the run's own read.")
      filter(expr(type == :product_plan))
      sort(id: :desc)
      authorize?(false)
    end

    first :settled_brief_content, :artifacts, :content do
      description("What the run's newest brief settled: brief, render, clients and items.")
      filter(expr(type == :settled_brief))
      sort(id: :desc)
      authorize?(false)
    end
  end

  calculations do
    calculate :kind, :atom, Axonn.Engine.Run.Kind do
      public?(true)
    end
  end
end
