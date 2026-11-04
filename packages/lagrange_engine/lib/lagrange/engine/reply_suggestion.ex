defmodule Lagrange.Engine.ReplySuggestion do
  @moduledoc """
  The next messages a stage's reply offered the person, as kept by
  `Lagrange.Engine.Suggestions.keep/1` (`agents/FR-293`). A run's newest row is
  its suggestions; `tenant_id` is copied from the run.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  postgres do
    table("engine_reply_suggestions")

    custom_indexes do
      index([:tenant_id, :id],
        name: "engine_reply_suggestions_tenant_id_id_index",
        concurrently: true
      )

      index([:run_id, :inserted_at], name: "engine_reply_suggestions_by_run")
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if({Lagrange.Scope.Checks.OwnsParent, parent: Run, attribute: :run_id})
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

    attribute :role, Lagrange.Engine.Role do
      allow_nil?(false)
      public?(true)
    end

    attribute :items, {:array, :map} do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    read :read do
      description("Every set of suggestions the caller's tenant can see.")
      primary?(true)
    end

    read :latest do
      description("The run's newest set of suggestions, or none.")
      get?(true)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [inserted_at: :desc, id: :desc], limit: 1))
    end

    read :for_run do
      description("Every set of suggestions of one run, oldest first.")

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    create :offer do
      description("Records the suggestions a stage's reply kept, with the run's tenant.")
      accept([:run_id, :tenant_id, :role, :items])
    end
  end

  validations do
    validate({Lagrange.Engine.Validations.DeclaredBy, fields: [role: :role]})
  end
end
