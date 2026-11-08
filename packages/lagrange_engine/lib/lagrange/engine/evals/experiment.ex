defmodule Lagrange.Engine.Evals.Experiment do
  @moduledoc """
  An online experiment over routes (`agents/FR-283`): the routes and plans it
  applies to, its allocation, guardrails and the minimum runs per arm. Its
  arms are `Lagrange.Engine.Evals.ExperimentArm` rows, and the projects it assigned are
  `Lagrange.Engine.Evals.ExperimentAssignment` rows.

  `:start` refuses while another experiment that shares a route is running or
  paused, and locks each arm's layers (`Lagrange.Engine.Evals.Experiments.Start`).

  Platform configuration: operators read it; only an operator granted
  `configures_agents?` writes it, and each write is audited with its `reason`.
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

  @statuses [:draft, :running, :paused, :stopped, :concluded]
  @live [:running, :paused]

  @doc "The statuses in which an experiment holds its routes and its arms are locked."
  @spec live() :: [atom()]
  def live, do: @live

  postgres do
    table("engine_eval_experiments")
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
    initial_states([:draft])
    default_initial_state(:draft)
    state_attribute(:status)

    transitions do
      transition(:start, from: :draft, to: :running)
      transition(:pause, from: :running, to: :paused)
      transition(:resume, from: :paused, to: :running)
      transition(:stop, from: [:running, :paused], to: :stopped)
      transition(:conclude, from: :stopped, to: :concluded)
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform configuration: an experiment names routes and plans, never a tenant's " <>
        "content; no tenant actor reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, match: ~r/\A[a-z0-9][a-z0-9_-]*\z/)
    end

    attribute :hypothesis, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:draft)
      constraints(one_of: @statuses)
    end

    attribute :routes, {:array, Lagrange.Engine.RouteName} do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1)
    end

    attribute :plans, {:array, :atom} do
      allow_nil?(false)
      public?(true)
      default([])
    end

    attribute :allocation_percent, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 0, max: 100)
    end

    attribute :guardrails, :map do
      allow_nil?(false)
      public?(true)
      default(%{"wall_rate" => 0.10, "failure_rate" => 0.05, "cost_ratio" => 1.5})
    end

    attribute :min_runs_per_arm, :integer do
      allow_nil?(false)
      public?(true)
      default(30)
      constraints(min: 1)
    end

    attribute :stopped_by, :atom do
      allow_nil?(true)
      public?(true)
      constraints(one_of: [:operator, :guardrail])
    end

    attribute :stop_code, :atom do
      allow_nil?(true)
      public?(true)
      constraints(one_of: [:sample_ratio, :wall_rate, :failure_rate, :cost_ratio])
    end

    attribute(:stop_facts, :map, allow_nil?: true, public?: true)

    attribute :author_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    has_many :arms, Lagrange.Engine.Evals.ExperimentArm do
      public?(true)
      sort(key: :asc)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every experiment, for operators.")
    end

    read :running_for_route do
      description("The experiment running on a route, if any; at most one is (D6).")
      get?(true)

      argument :route, :atom do
        allow_nil?(false)
      end

      filter(expr(status == :running and ^arg(:route) in routes))
    end

    create :define do
      description("Defines a draft experiment; its arms are added before it starts.")

      accept([
        :key,
        :hypothesis,
        :routes,
        :plans,
        :allocation_percent,
        :guardrails,
        :min_runs_per_arm
      ])

      argument(:reason, :string, allow_nil?: false)
      change(Lagrange.Engine.Evals.Experiments.Author)
      change(Audit)
    end

    update :start do
      description("""
      Starts a draft: refused while another live experiment shares a route,
      or without one control and one treatment arm; locks each arm's layers.
      """)

      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: :draft})
      change(transition_state(:running))
      change(Lagrange.Engine.Evals.Experiments.Start)
      change(Audit)
    end

    update :pause do
      description("Pauses a running experiment: it assigns nothing and its arms are ignored.")
      require_atomic?(false)
      accept([:stop_code, :stop_facts])
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: :running})
      change(transition_state(:paused))
      change(Audit)
    end

    update :resume do
      description("Resumes a paused experiment.")
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: :paused})
      change(transition_state(:running))
      change(set_attribute(:stop_code, nil))
      change(set_attribute(:stop_facts, nil))
      change(Audit)
    end

    update :stop do
      description("""
      Stops a live experiment for good: its projects run on control settings,
      and its assignments are kept for the record.
      """)

      require_atomic?(false)
      accept([:stopped_by, :stop_code, :stop_facts])
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: [:running, :paused]})
      change(transition_state(:stopped))

      change(fn changeset, _context ->
        if Ash.Changeset.get_attribute(changeset, :stopped_by),
          do: changeset,
          else: Ash.Changeset.force_change_attribute(changeset, :stopped_by, :operator)
      end)

      change(Audit)
    end

    update :conclude do
      description("Closes a stopped experiment once its result is recorded.")
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false)
      change({RequireState, state: :stopped})
      change(transition_state(:concluded))
      change(Audit)
    end
  end

  identities do
    identity(:one_experiment_per_key, [:key])
  end
end
