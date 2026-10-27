defmodule Lagrange.Engine.Evals.Replay do
  @moduledoc """
  A replay of an experiment over one version of a golden set
  (`agents/FR-284`): prepared with its estimate, started only by an
  operator's confirming `:start`, and finished when every pair's runs end.
  Its runs are the house tenant's, `origin: replay`, one per item and arm,
  each item's two recorded as an `Lagrange.Engine.Evals.ReplayPair`.

  Platform records: operators read them; only an operator granted
  `configures_agents?` prepares or starts one, and each act is audited with
  its `reason`.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine, Lagrange.Resource]

  alias Lagrange.Resource.Changes.Audit
  alias Lagrange.Resource.Changes.RequireState

  postgres do
    table("engine_eval_replays")

    custom_indexes do
      index([:arm_a_id], name: "engine_eval_replays_arm_a_id_index")
      index([:arm_b_id], name: "engine_eval_replays_arm_b_id_index")
      index([:experiment_id], name: "engine_eval_replays_experiment_id_index")
      index([:golden_set_id], name: "engine_eval_replays_golden_set_id_index")
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(Lagrange.Resource.Checks.ActorIsOperator)
    end

    policy action_type([:create, :update]) do
      forbid_unless(Lagrange.Resource.Checks.ActorIsOperator)
      authorize_if(actor_attribute_equals(:configures_agents?, true))
    end
  end

  state_machine do
    initial_states([:prepared])
    default_initial_state(:prepared)
    state_attribute(:status)

    transitions do
      transition(:start, from: :prepared, to: :running)
      transition(:finish, from: :running, to: :finished)
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform records of a comparison run in the house tenant; the runs it starts are " <>
        "the house tenant's own and isolated as runs are"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :golden_set_version, :integer do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:prepared)
      constraints(one_of: [:prepared, :running, :finished])
    end

    attribute :estimated_cost_usd, :decimal do
      allow_nil?(false)
      public?(true)
      writable?(false)
    end

    # `Lagrange.Engine.Evals.Replays.estimate/2`'s facts: items, runs and each route's
    # cost per run with its source.
    attribute :estimate, :map do
      allow_nil?(false)
      public?(true)
      writable?(false)
      default(%{})
    end

    attribute :mode, :atom do
      allow_nil?(false)
      public?(true)
      default(:live)
      constraints(one_of: [:live, :record, :recorded])
    end

    attribute(:recorded_from_id, :uuid, public?: true)

    attribute :started_by_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :experiment, Lagrange.Engine.Evals.Experiment do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :golden_set, Lagrange.Engine.Evals.GoldenSet do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :arm_a, Lagrange.Engine.Evals.ExperimentArm do
      allow_nil?(false)
      public?(true)
      attribute_writable?(false)
    end

    belongs_to :arm_b, Lagrange.Engine.Evals.ExperimentArm do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    has_many :pairs, Lagrange.Engine.Evals.ReplayPair do
      public?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every replay, for operators.")
    end

    create :prepare do
      description("""
      Prepares a replay: the golden set's version and the estimate, shown
      before anything starts. Nothing runs until `:start`.
      """)

      accept([:experiment_id, :golden_set_id, :arm_b_id, :mode, :recorded_from_id])
      argument(:reason, :string, allow_nil?: false)
      change(Lagrange.Engine.Evals.Replays.Prepare)
      change(Audit)
    end

    update :start do
      description("Starts a prepared replay: the operator's confirmation of its estimate.")
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: :prepared})
      change(transition_state(:running))

      change(fn changeset, %{actor: actor} ->
        if Lagrange.Resource.operator?(actor),
          do: Ash.Changeset.force_change_attribute(changeset, :started_by_id, actor.id),
          else: changeset
      end)

      change(Audit)

      change(
        after_action(fn _changeset, replay, _context ->
          with {:ok, _job} <- Lagrange.Engine.Evals.Replays.ReplayWorker.enqueue(replay),
               do: {:ok, replay}
        end)
      )
    end

    update :finish do
      description("Marks a running replay finished once every pair's runs have ended.")
      require_atomic?(false)
      change({RequireState, state: :running})
      change(transition_state(:finished))
    end
  end
end
