defmodule Lagrange.Hosting.Deployment do
  @moduledoc """
  One application of one artifact to one environment, and the durable record of
  how it went.

  The state machine's states are the only publish vocabulary: there is no
  separate `phase` enum, and the monitor renders what the row holds. A clean
  rollback ends `:rolled_back` (serving what it served before); a failed
  rollback ends `:failed`, serving neither. A build that waits for room and is
  cancelled ends `:cancelled`, serving what it served before. A publish refused at admission
  also ends `:failed`, with `failure_phase: :admit`; only `(state,
  failure_phase)` together tell the two apart.

  `tier_reason` is required on every row. `failure_phase` carries `:admit` for a
  refusal before any phase runs, alongside build, migrate, apply, smoke and
  rollback; it, `failure_output` and `state` are persisted, so a cold load renders
  the outcome.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine, Lagrange.Resource, Lagrange.Resource.Effects]

  @terminal_states [:live, :rolled_back, :failed, :cancelled]

  @in_flight_states [
    :admitted,
    :proving,
    :building,
    :awaiting_capacity,
    :migrating,
    :applying,
    :smoking,
    :rolling_back
  ]

  @doc """
  The states a deployment can end in.

  Exported so a caller asserts totality over this list rather than restating
  it; a restated list agrees with itself forever.
  """
  @spec terminal_states() :: [atom()]
  def terminal_states, do: @terminal_states

  @doc "The states in which a deployment is still doing something."
  @spec in_flight_states() :: [atom()]
  def in_flight_states, do: @in_flight_states

  postgres do
    table("hosting_deployments")

    custom_indexes do
      index([:owner_ref, :id], name: "hosting_deployments_owner_ref_id_index", concurrently: true)

      index([:environment_ref, :id],
        name: "hosting_deployments_environment_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    # ⚠️ Not schema-isolated, so this filter is the only boundary between two owners.
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  state_machine do
    initial_states([:admitted])
    default_initial_state(:admitted)

    transitions do
      # Only along the declared moves; a build that finds no room waits in
      # `:awaiting_capacity` (`sandbox/FR-321`).
      transition(:advance, from: :admitted, to: [:proving, :building, :failed])
      transition(:advance, from: :proving, to: [:building, :rolling_back, :failed])

      transition(:advance,
        from: :building,
        to: [:migrating, :awaiting_capacity, :rolling_back, :failed]
      )

      transition(:advance,
        from: :awaiting_capacity,
        to: [:building, :rolling_back, :failed, :cancelled]
      )

      transition(:advance, from: :migrating, to: [:applying, :rolling_back, :failed])
      transition(:advance, from: :applying, to: [:smoking, :rolling_back, :failed])
      transition(:advance, from: :smoking, to: [:live, :rolling_back, :failed])
      transition(:advance, from: :rolling_back, to: [:rolled_back, :failed])
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  effects do
    effect(:register_published_payment_webhook,
      on: [:advance],
      run: Lagrange.Hosting.Deployment.Effects.RegisterPaymentWebhook,
      payload: &Lagrange.Hosting.Deployment.Effects.environment/1,
      when: &Lagrange.Hosting.Deployment.Effects.live?/1
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :artifact_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :environment_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :previous_artifact_ref, :uuid do
      public?(true)
    end

    attribute :tier, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:reload, :restart, :replace])
    end

    attribute :tier_reason, :string do
      allow_nil?(false)
      public?(true)
    end

    # A replacement that rebuilds the sandbox's compute rather than starting a
    # candidate beside the serving slot (`routing/FR-033/S2`).
    attribute :in_place, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # Declared by `AshStateMachine` above; restated here only to pin
    # `allow_nil?(false)` and the closed set, which the extension does not.
    attribute :state, :atom do
      allow_nil?(false)
      public?(true)
      default(:admitted)
      constraints(one_of: @in_flight_states ++ @terminal_states)
    end

    attribute :failure_phase, :atom do
      public?(true)
      constraints(one_of: [:admit, :prove, :build, :migrate, :apply, :smoke, :rollback])
    end

    attribute :failure_output, :string do
      public?(true)
    end

    attribute :started_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :finished_at, :utc_datetime_usec do
      public?(true)
    end

    attribute :waiting_since, :utc_datetime_usec do
      description(
        "When the build began waiting for room on the host, while it waits (`sandbox/FR-324`)."
      )

      public?(true)
    end

    attribute :wait_detail, :string do
      description("What the build is waiting for, while it waits (`sandbox/FR-324`).")
      public?(true)
    end

    attribute :phase_times, :map do
      description(
        "When the deployment entered each state it advanced to, state name to ISO 8601 (`sandbox/FR-257`)."
      )

      allow_nil?(false)
      public?(true)
      default(%{})
    end
  end

  actions do
    read :read do
      description("Every deployment the actor owns.")
      primary?(true)
    end

    create :admit do
      description("""
      Opens a deployment record at `:admitted`, with the tier and the reason for
      it already decided. Both are required at creation rather than filled in
      later, because a row that exists without them is a window in which the
      platform has started moving a customer's site and cannot say why it chose
      how to move it.
      """)

      accept([:owner_ref, :previous_artifact_ref, :started_at])

      argument :environment_ref, :uuid do
        allow_nil?(false)
      end

      argument :artifact_ref, :uuid do
        allow_nil?(false)
      end

      argument :tier, :atom do
        allow_nil?(false)
        constraints(one_of: [:reload, :restart, :replace])
      end

      argument :tier_reason, :string do
        allow_nil?(false)
      end

      validate({Lagrange.Operators.Validations.HouseWorkOnly, field: :owner_ref})

      change(set_attribute(:environment_ref, arg(:environment_ref)))
      change(set_attribute(:artifact_ref, arg(:artifact_ref)))
      change(set_attribute(:tier, arg(:tier)))
      change(set_attribute(:tier_reason, arg(:tier_reason)))
    end

    update :advance do
      description("""
      Moves the deployment to the next state in its lifecycle. The target is an
      argument and the move is checked against the declared transitions, so a
      caller cannot invent a state and cannot skip out of a terminal one.

      `started_at` is stamped on the first move off `:admitted` and
      `finished_at` on the move into a terminal state, so the two timestamps
      mean the same thing on every path without a second action to set them.
      """)

      require_atomic?(false)

      accept([])

      argument :to, :atom do
        allow_nil?(false)
      end

      change(get_and_lock_for_update())

      change(fn changeset, _context ->
        target = Ash.Changeset.get_argument(changeset, :to)

        Ash.Changeset.before_action(changeset, fn locked ->
          locked
          |> AshStateMachine.transition_state(target)
          |> stamp_started(target)
          |> stamp_finished(target)
          |> stamp_phase(target)
        end)
      end)

      change(Lagrange.Hosting.Changes.DiscardPageSnapshot)
    end

    update :retarget do
      description("""
      Points a deployment still proving at the plan made after its proof
      committed files (`sandbox/FR-248`).
      """)

      require_atomic?(false)
      accept([:artifact_ref, :tier, :tier_reason])
    end

    update :mark_in_place do
      description("""
      Records that this replacement rebuilds the sandbox's compute, so the
      route source withholds the environment until the deployment is live
      (`routing/FR-033/S2`).
      """)

      accept([])
      change(set_attribute(:in_place, true))
    end

    update :wait_for_room do
      description("Sets or clears the build's wait for room on the host (`sandbox/FR-324`).")

      require_atomic?(false)
      accept([:waiting_since, :wait_detail])
    end

    update :attach_failure do
      description("""
      Records which phase failed and the output captured from it. Separate from
      `:advance` because the two are not the same fact: a deployment can move to
      `:rolling_back` for a failure whose output is still being trimmed, and a
      rollback that fails attaches a *second* phase to a row already carrying
      one.
      """)

      require_atomic?(false)
      accept([])

      argument :failure_phase, :atom do
        allow_nil?(false)
        constraints(one_of: [:admit, :prove, :build, :migrate, :apply, :smoke, :rollback])
      end

      argument :failure_output, :string do
        allow_nil?(true)
      end

      change(set_attribute(:failure_phase, arg(:failure_phase)))
      change(set_attribute(:failure_output, arg(:failure_output)))
    end

    read :in_flight_for do
      description("The deployments still doing work against any of the given environments.")

      argument :environment_refs, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(expr(environment_ref in ^arg(:environment_refs) and state in ^@in_flight_states))
    end

    read :replacing_in_place do
      description("""
      The in-place replacements among the given environments whose compute is
      unproven: up and not yet smoked, or being put back after a failure
      (`routing/FR-033/S2`, `/S3`).
      """)

      argument :environment_refs, {:array, :uuid} do
        allow_nil?(false)
      end

      filter(
        expr(
          environment_ref in ^arg(:environment_refs) and tier == :replace and in_place == true and
            state in [:applying, :smoking, :rolling_back]
        )
      )
    end

    read :finished_for do
      description("""
      One deployment by id, only if it has ended and ran against one of the
      given environments.
      """)

      argument :environment_refs, {:array, :uuid} do
        allow_nil?(false)
      end

      argument :id, :uuid do
        allow_nil?(false)
      end

      filter(
        expr(
          id == ^arg(:id) and environment_ref in ^arg(:environment_refs) and
            state in ^@terminal_states
        )
      )
    end

    read :last_finished_for do
      description("The newest deployment that ended against one environment, if any.")

      argument :environment_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(environment_ref == ^arg(:environment_ref) and state in ^@terminal_states))
      prepare(build(sort: [id: :desc], limit: 1))
    end

    read :history do
      description("""
      Every deployment against one environment, newest first — what the
      environment's own history panel reads, and the one definition of it.
      """)

      argument :environment_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(environment_ref == ^arg(:environment_ref)))

      # ⚠️ Sorted on the primary key: `uuid_v7_primary_key` is time-ordered, and
      # `started_at` is null for admission refusals, which would sort arbitrarily.
      prepare(build(sort: [id: :desc]))
    end
  end

  defp stamp_started(changeset, target) do
    if target in @in_flight_states and target != :admitted and is_nil(changeset.data.started_at) do
      Ash.Changeset.force_change_attribute(changeset, :started_at, DateTime.utc_now())
    else
      changeset
    end
  end

  defp stamp_phase(changeset, target) do
    times =
      Map.put(
        changeset.data.phase_times || %{},
        to_string(target),
        DateTime.utc_now() |> DateTime.to_iso8601()
      )

    Ash.Changeset.force_change_attribute(changeset, :phase_times, times)
  end

  defp stamp_finished(changeset, target) do
    if target in @terminal_states and is_nil(changeset.data.finished_at) do
      Ash.Changeset.force_change_attribute(changeset, :finished_at, DateTime.utc_now())
    else
      changeset
    end
  end
end
