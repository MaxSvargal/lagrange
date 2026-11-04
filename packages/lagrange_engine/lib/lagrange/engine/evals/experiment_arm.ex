defmodule Lagrange.Engine.Evals.ExperimentArm do
  @moduledoc """
  One arm of an `Lagrange.Engine.Evals.Experiment` (`agents/FR-283`): control, or a
  treatment that differs only by its profile layers at `arm` scope, keyed by
  this row's id.

  An arm is added while its experiment is a draft. `locked` is written once,
  when the experiment starts: the version and digest of each of the arm's
  layers and of each prompt version they name.

  Platform configuration, written and read by operators as its experiment is.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("engine_eval_experiment_arms")

    references do
      reference(:experiment, on_delete: :delete)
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

  tenant_isolation do
    isolated?(false)

    reason(
      "platform configuration: an arm names profile layers, never a tenant's content; " <>
        "no tenant actor reads or writes it"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :key, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, match: ~r/\A[a-z0-9][a-z0-9_-]*\z/)
    end

    attribute :control?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute :weight, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end

    attribute(:locked, :map, allow_nil?: true, public?: true)

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :experiment, Lagrange.Engine.Evals.Experiment do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every arm, for operators.")
    end

    read :for_experiment do
      description("An experiment's arms, control first.")

      argument :experiment_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(experiment_id == ^arg(:experiment_id)))
      prepare(build(sort: [control?: :desc, key: :asc]))
    end

    create :add do
      description("Adds an arm to a draft experiment.")
      accept([:experiment_id, :key, :control?, :weight])
      argument(:reason, :string, allow_nil?: false)
      validate(Lagrange.Engine.Evals.Experiments.Draft)
      change(Lagrange.Resource.Changes.Audit)
    end

    update :lock do
      description(
        "Records the layer and prompt versions an arm runs on, as its experiment starts."
      )

      accept([:locked])
    end
  end

  identities do
    identity(:one_arm_per_key, [:experiment_id, :key])
  end
end
