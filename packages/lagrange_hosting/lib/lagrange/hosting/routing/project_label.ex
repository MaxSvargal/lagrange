defmodule Lagrange.Hosting.Routing.ProjectLabel do
  @moduledoc """
  The subdomain label a project holds on the platform's base domain.

  One row per project, one project per label. Every environment of that
  project is addressed from this one label: production on the label itself,
  staging and development on its qualified forms (`Lagrange.Hosting.Routing.Label.qualify/2`
  and `Lagrange.Hosting.Routing.Label.qualify_development/2`).

  The label is chosen once, by walking past what is taken, so it is stored;
  `Lagrange.Hosting.Routing.DomainRegistration` is the half that is served.

  Un-scoped: the label namespace is global across every tenant. `tenant_id` is carried
  for policies, not for the data layer to scope on.

  The row outlives every environment: destroying an environment frees the
  hostname and keeps the label, so recreating it reclaims the address a
  builder already shared. The label is released with the project.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("routing_project_labels")

    custom_indexes do
      index([:tenant_id, :id],
        name: "routing_project_labels_tenant_id_id_index",
        concurrently: true
      )
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # ⚠️ Claiming and releasing are the platform's (provisioning and teardown,
    # `authorize?: false`); a tenant-reachable claim would let a tenant choose its
    # own public hostname.
    policy action_type([:create, :destroy]) do
      forbid_if(always())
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

    attribute :project_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :label, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    create :claim do
      description("""
      Records a project's claim on one label.

      Takes a fully-formed candidate rather than a project name: choosing the
      candidate means reading what is already claimed, and that walk belongs to
      `Lagrange.Hosting.Routing.Allocate`, not here. What this action is for is the moment
      two walks pick the same answer at once — the unique index refuses one of
      them, and the loser continues walking (`routing/FR-041`).
      """)

      accept([:project_id, :label, :tenant_id])

      validate(Lagrange.Hosting.Routing.Validations.ClaimableLabel)
    end

    read :for_project do
      description("The label a project holds, if it holds one.")
      get?(true)
      argument(:project_id, :uuid, allow_nil?: false)
      prepare(build(limit: 1))
      filter(expr(project_id == ^arg(:project_id)))
    end

    read :by_label do
      description("""
      Whether a candidate label is already claimed — the walk's lookup.

      ⚠️ This narrows the field; it does not decide. An implementation whose
      correctness rests on this read rather than on the unique index has
      written the check-then-act bug `routing/FR-041` names.
      """)

      get?(true)
      argument(:label, :string, allow_nil?: false)
      prepare(build(limit: 1))
      filter(expr(label == ^arg(:label)))
    end

    destroy :release do
      description("""
      Gives the name back, when the project itself is gone.

      Deliberately NOT reachable from environment teardown: an environment
      destroyed and recreated must reclaim the address it had
      (`routing/FR-046`), and releasing the label there would hand the name to
      whoever allocates next.
      """)
    end
  end

  identities do
    identity(:unique_label, [:label])

    identity(:one_label_per_project, [:project_id])
  end
end
