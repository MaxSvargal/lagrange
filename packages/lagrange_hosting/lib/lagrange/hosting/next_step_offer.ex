defmodule Lagrange.Hosting.NextStepOffer do
  @moduledoc """
  A next step from an application's `lagrange.yaml` that was offered on its
  project, so it is offered once. Owner-scoped like
  `Lagrange.Hosting.Installation`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  alias Lagrange.Hosting.ApplicationSecret.Changes

  postgres do
    table("hosting_next_step_offers")

    custom_indexes do
      index([:owner_ref, :id],
        name: "hosting_next_step_offers_owner_ref_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy always() do
      authorize_if(Lagrange.Hosting.OwnerCheck)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:owner_ref)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :owner_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :project_ref, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :step_id, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :run_id, :uuid do
      description("The run whose suggestions carried the step.")
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:offered_at)
  end

  actions do
    read :read do
      primary?(true)
      description("Every offered step, across projects; policies narrow it to the actor's.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :for_project do
      description("The next steps already offered on one project.")

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      filter(expr(project_ref == ^arg(:project_ref)))
    end

    create :record do
      description("Records that a run offered a step; a step is recorded once per project.")
      accept([:step_id, :run_id])

      argument :project_ref, :uuid do
        allow_nil?(false)
      end

      change(set_attribute(:project_ref, arg(:project_ref)))
      change(Changes.OwnFromProject)
    end
  end

  identities do
    identity(:unique_step, [:project_ref, :step_id])
  end
end
