defmodule Lagrange.Engine.Gate do
  @moduledoc """
  A run suspended for a human decision.

  Opening a gate **is** suspending the run: as two caller writes there is no
  safe order (gate first leaves a running run with a gate against it; park first
  leaves a parked run with nothing to decide). `Lagrange.Engine.Changes.SuspendRun`
  parks the run in an `after_action` hook on `:open`, in the same transaction.

  One open gate per run, by a partial unique index on `(run_id) WHERE state =
  'open'`: two open gates would leave no defined resume point.

  A decision for a gate that expired meanwhile must be refused
  **distinguishably** and never revive the run. `:decide` transitions
  `:open -> :decided` and `AshStateMachine` refuses otherwise; the state is read
  back only to label the refusal.

  Expiry is a sweep, not a timer, so a gate survives a platform restart.

  `rejection_disposition` records which of two things a rejection did (retry or
  terminate); it is `nil` for every gate that was not rejected.
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [AshStateMachine, AshOban, Lagrange.Resource, Lagrange.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  alias Lagrange.Engine.Run

  # Two dispositions, and no third: a rejection either sends the work
  # back or ends the run.
  @dispositions [:retry, :terminate]

  @doc "The closed set of gate kinds."
  @spec kinds() :: [atom()]
  def kinds, do: Lagrange.Engine.GateKind.values()

  @doc "The closed set of rejection dispositions."
  @spec dispositions() :: [atom()]
  def dispositions, do: @dispositions

  postgres do
    table("engine_gates")

    custom_indexes do
      index([:tenant_id, :id], name: "engine_gates_tenant_id_id_index", concurrently: true)
      index([:stage_id], name: "engine_gates_stage_id_index", all_tenants?: true)

      # ⚠️ `all_tenants?: true` keeps this index on `run_id` ALONE: AshPostgres
      # would otherwise prefix `tenant_id`, which says only "one open gate per
      # run per tenant", weaker than the moduledoc's rule.
      index([:run_id],
        name: "engine_gates_one_open_per_run",
        unique: true,
        all_tenants?: true,
        where: "state = 'open'",
        message: "this run already has an open decision gate"
      )

      # `:expired_and_open`, read once per tenant by the `:expire` trigger.
      # AshPostgres prefixes `tenant_id`.
      index([:expires_at],
        name: "engine_gates_open_expiry",
        where: "state = 'open'",
        concurrently: true
      )
    end
  end

  state_machine do
    initial_states([:open])
    default_initial_state(:open)

    transitions do
      transition(:decide, from: :open, to: :decided)
      transition(:reject, from: :open, to: :rejected)
      transition(:expire, from: :open, to: :expired)
      # A gate whose run was cancelled underneath it. Distinct from `:expired`
      # because nothing timed out -- collapsing them would make "nobody
      # answered" and "the run was stopped" the same fact.
      transition(:cancel, from: :open, to: :cancelled)
    end
  end

  # The gate-expiry sweep as a per-record trigger. No `where:`: the
  # `:expired_and_open` read already states the filter.
  #
  # `scheduler_cron` falls back to its `"* * * * *"` default. The queue is
  # `trigger_convergence`, configured in `config/config.exs`: `AshOban.config/2`
  # refuses to boot with a trigger whose queue is unconfigured.
  oban do
    # The tenant source for every trigger on this resource.
    list_tenants(Lagrange.Engine.Tenants.ListActive)

    triggers do
      trigger :expire do
        action(:expire)
        read_action(:expired_and_open)

        # A platform sweep, not a request on anyone's behalf. Set explicitly so
        # a config change elsewhere cannot start persisting an actor here.
        actor_persister(:none)

        # One queue shared with the other convergence triggers, so repair work
        # never competes with a live run stage in `:stages`.
        queue(:trigger_convergence)

        # Named explicitly, per `AshOban`'s warning: a derived module name would
        # orphan enqueued jobs if the trigger were renamed.
        worker_module_name(Lagrange.Engine.Gate.AshOban.Worker.Expire)
        scheduler_module_name(Lagrange.Engine.Gate.AshOban.Scheduler.Expire)
      end
    end
  end

  preparations do
    prepare(Lagrange.Engine.Tenants.OnlyWhileActive, on: [:read, :action])
  end

  # Isolated on a column of its own (`strategy: attribute` on `tenant_id`),
  # unlike `Stage` and `RunEvent`, which reach the tenant through their run.
  #
  # ⚠️ The policies below still read the run and are the isolation guarantee: a
  # row whose own `tenant_id` drifted from its run's is refused. The column adds
  # the data-layer filter and a create stamped from the tenant.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    # The platform-admin bypass (an actor that names itself an admin, never
    # ambient scope) is prepended here by `Lagrange.Resource.OperatorAccess`; see
    # that module for why it cannot be a fragment.
    #
    # ⚠️ The `:expire` trigger runs with `actor_persister: :none`, so without this
    # bypass the policies below would filter every gate to nothing and report an
    # empty pass instead of a failed job.
    #
    # `AshOban.Checks.AshObanInteraction` matches `context.private.ash_oban?`,
    # which the JSON API and GraphQL strip; other Elixir code could set it, as
    # any internal caller can lie about its own context.
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(always())
    end

    # Reads the run's tenant, not this row's own column, so a row whose
    # `tenant_id` drifted from its run's is refused.
    policy action_type(:read) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: Lagrange.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action(:answer) do
      authorize_if({Lagrange.Scope.Checks.Granted, grant: "gates:write"})
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    # The tenant this gate's run belongs to. Stamped from the run by
    # `Changes.StampTenantFromRun` when the caller supplies no tenant of its
    # own, so the two can never disagree about which tenant opened the gate.
    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # ⚠️ The type is the vocabulary, so the closed set is not a `one_of`
    # constraint restating it.
    attribute :kind, Lagrange.Engine.GateKind do
      allow_nil?(false)
      public?(true)
    end

    # What decision is awaited. A map, so this resource does not need to know the
    # shape of a design variant.
    attribute :awaited, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    # The configured maximum wait, materialised per gate: a gate opened under one
    # setting expires under it, and a configuration change re-dates nothing.
    attribute :expires_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute(:decision, :map, public?: true)
    attribute(:decided_at, :utc_datetime_usec, public?: true)

    attribute :rejection_disposition, :atom do
      public?(true)
      constraints(one_of: @dispositions)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    # The stage that opened it. A decision resumes at the stage *following* this
    # one, so it is the resume point's only anchor and cannot be nil.
    belongs_to :stage, Lagrange.Engine.Stage do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Every decision gate the caller's tenant can see.")
      primary?(true)
    end

    read :for_run do
      description("""
      Every gate of one run, oldest first.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    read :open_for_run do
      description("""
      The gates of one run that are still awaiting an answer.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id) and state == :open))
    end

    # The expiry sweep. `expires_at < now()` is evaluated by the database, so one
    # scan uses one moment.
    read :expired_and_open do
      description("""
      Open gates whose deadline has passed, soonest first. The comparison
      is evaluated by the database rather than against a timestamp the sweep
      captured, so a scan taking many moments does not judge every row against the
      one it began at.
      """)

      filter(expr(state == :open and expires_at < now()))
      prepare(build(sort: [expires_at: :asc]))

      # The `AshOban` trigger below streams
      # this action with `Ash.stream!/2`, which requires keyset pagination.
      pagination(keyset?: true, required?: false)
    end

    create :open do
      description("""
      Opens a gate and parks its run. The two are one operation, which is what stops
      a run continuing past a question nobody has answered.
      """)

      accept([:run_id, :stage_id, :kind, :awaited, :expires_at])

      # `tenant_id` is NOT accepted: it is the run's, and a caller that could
      # name it could open a gate in a tenant that does not own the run.
      change(Lagrange.Engine.Changes.StampTenantFromRun)

      # See the moduledoc: opening the gate and parking the run are one
      # operation, and this is what makes them one.
      change(Lagrange.Engine.Changes.SuspendRun)
    end

    # ⚠️ **All four say `require_atomic? false`, each paired with
    # `Lagrange.Resource.Changes.RequireState`. Do not remove either half.**
    #
    # `AshStateMachine.BuiltinChanges.TransitionState` does not settle the
    # decide/expire race in either form: two transitions out of `:open` can both
    # commit. `Lagrange.Resource.Changes.RequireState` puts `state = :open` in the
    # update's own filter; read its moduledoc first.
    #
    # ⚠️ `decided_at` is `atomic_update(:decided_at, expr(now()))`, the database's
    # clock: `set_attribute` casts eagerly and fails on an expression at run time.
    update :decide do
      description("""
      Records the answer and closes the gate. `state = :open` goes into the update's
      own filter, which is what settles the race: a guard in a subquery is evaluated
      against a snapshot taken when the statement began, so two transitions out of
      `:open` could both commit. The timestamp is the database's, which for an event
      the database is arbitrating is the better clock.
      """)

      argument :decision, :map do
        allow_nil?(false)
      end

      require_atomic?(false)

      change(transition_state(:decided))
      change({Lagrange.Resource.Changes.RequireState, state: :open})
      change(atomic_update(:decision, expr(^arg(:decision))))
      change(atomic_update(:decided_at, expr(now())))
    end

    update :amend do
      description("""
      Replaces the decision of a decided gate, for a choice a person may change
      before anything acts on it. `state = :decided` goes into the update's own
      filter, as on `:decide`.
      """)

      argument :decision, :map do
        allow_nil?(false)
      end

      require_atomic?(false)

      change({Lagrange.Resource.Changes.RequireState, state: :decided})
      change(atomic_update(:decision, expr(^arg(:decision))))
    end

    update :answer do
      description("""
      Answers the open gate with `decision` and resumes its run, through the
      gate kind's declared `answer` when it names one. A decision carrying
      `"action"` answers a gate that declares actions by that action.
      """)

      argument :decision, :map do
        allow_nil?(false)
      end

      require_atomic?(false)
      transaction?(false)
      manual(Lagrange.Engine.Gate.Answering)
    end

    update :reject do
      description("""
      Closes the gate with a disposition rather than a decision, so a reader can
      tell "they chose variant B" from "they rejected everything". Carries the same
      concurrency guard as `:decide`.
      """)

      argument :disposition, :atom do
        allow_nil?(false)
        constraints(one_of: @dispositions)
      end

      # Optional, and separate from `:decision`: a rejection may carry a reason
      # and is not a decision, so recording it as one would make a Studio view
      # unable to tell "they chose variant B" from "they rejected everything".
      argument(:decision, :map, default: %{})

      require_atomic?(false)

      change(transition_state(:rejected))
      change({Lagrange.Resource.Changes.RequireState, state: :open})
      change(atomic_update(:rejection_disposition, expr(^arg(:disposition))))
      change(atomic_update(:decision, expr(^arg(:decision))))
      change(atomic_update(:decided_at, expr(now())))
    end

    update :expire do
      description("""
      Closes an open gate whose deadline passed, and expires the run it belongs
      to. Carries the same concurrency guard as `:decide`, which is
      what stops a sweep and a decision both reporting success on one gate.
      """)

      require_atomic?(false)

      change(transition_state(:expired))
      change({Lagrange.Resource.Changes.RequireState, state: :open})
      # This also expires the run. See the change's own moduledoc.
      change(Lagrange.Engine.Changes.ExpireRunWithGate)
      change(Lagrange.Engine.Changes.TellPhaseOfExpiry)
    end

    update :cancel do
      description("""
      Closes an open gate because the run it belongs to ended. Carries the same
      concurrency guard as `:decide`.
      """)

      require_atomic?(false)

      change(transition_state(:cancelled))
      change({Lagrange.Resource.Changes.RequireState, state: :open})
    end
  end

  validations do
    validate({Lagrange.Engine.Validations.DeclaredBy, fields: [kind: :gate]})
  end

  # `global?(true)` is not optional here. The `:expire` trigger runs with
  # `actor_persister: :none` and therefore no tenant, and `:expired_and_open`
  # sweeps every tenant's gates in one scan -- a non-global multitenant
  # resource refuses a query with no tenant, so the sweep would stop finding
  # the rows it exists to find.
  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end
end
