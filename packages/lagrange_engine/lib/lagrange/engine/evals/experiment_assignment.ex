defmodule Lagrange.Engine.Evals.ExperimentAssignment do
  @moduledoc """
  The arm a project was assigned in an experiment (`agents/FR-283`),
  recorded once at its first eligible run and kept after the experiment
  stops. `one_assignment_per_project` makes a concurrent second assignment
  lose, and its caller reads the winner.

  Isolated by its `tenant_id`, like the run it is read for; operators read it
  through the admin bypass.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_engine,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  postgres do
    table("engine_eval_experiment_assignments")

    identity_index_names(
      one_assignment_per_project: "engine_eval_experiment_assignments_one_per_project_index"
    )

    custom_indexes do
      index([:tenant_id, :id],
        name: "engine_eval_experiment_assignments_tenant_id_id_index",
        concurrently: true
      )

      index([:arm_id], name: "engine_eval_experiment_assignments_arm_id_index")
    end

    references do
      reference(:experiment, on_delete: :delete)
      reference(:arm, on_delete: :delete)
    end
  end

  policies do
    policy action_type([:read, :create]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :experiment, Lagrange.Engine.Evals.Experiment do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    belongs_to :arm, Lagrange.Engine.Evals.ExperimentArm do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      primary?(true)
      description("Every assignment the caller's tenant can see.")
    end

    read :for_project do
      description("A project's assignment in one experiment, if it has one.")
      get?(true)

      argument :experiment_id, :uuid do
        allow_nil?(false)
      end

      argument :project_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(experiment_id == ^arg(:experiment_id) and project_id == ^arg(:project_id)))
    end

    create :assign do
      description("Records a project's arm at its first eligible run.")
      accept([:tenant_id, :experiment_id, :project_id, :arm_id])
    end
  end

  identities do
    identity(:one_assignment_per_project, [:experiment_id, :project_id])
  end
end
