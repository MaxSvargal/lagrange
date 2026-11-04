defmodule Lagrange.Hosting.Routing.ProjectLabel do
  @moduledoc """
  The subdomain label a project holds on the platform's base domain.

  One row per project, one project per label. Every environment of that
  project is addressed from this one label: production on the label itself,
  staging and development on its qualified forms (`Lagrange.Hosting.Routing.Label.qualify/2`
  and `Lagrange.Hosting.Routing.Label.qualify_development/2`).

  The row exists because a label chosen by avoidance cannot be recomputed: a
  pretty name is picked by walking past what is already taken, so the answer
  depends on when you ask. The only way every reader agrees is for there to be
  one stored fact. This is the half that is chosen once;
  `Lagrange.Hosting.Routing.DomainRegistration` is the half that is served.

  Lives here rather than on `Lagrange.Hosting.Project` because the namespace it
  claims — a uniqueness constraint over the platform's public hostnames — is
  routing's, not the sandbox domain's.

  Un-scoped, deliberately: the label namespace is global across every tenant,
  and it is consulted on the path that produces a tenant context rather than
  one that has it. A tenant-scoped label table would make `sunny-harbor`
  claimable once per tenant — two tenants holding one public hostname.
  `tenant_id` is carried so policies have something to read, not so the data
  layer can scope on it.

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
    # A tenant may see the labels its own projects hold — the Studio settings
    # surface shows the address, and the address is the label. Nothing else
    # about these rows is tenant business.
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

    # A plain uuid rather than a `belongs_to`. The label's lifetime is not the
    # project row's: it is claimed before provisioning finishes and released by
    # the project's own teardown, and a foreign key from routing into the
    # sandbox domain's table would make the routing namespace's integrity
    # depend on the order two domains happen to delete in.
    attribute :project_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    # The claim. Uniqueness here IS uniqueness over hostnames — see
    # `identities` below.
    attribute :label, :string do
      allow_nil?(false)
      public?(true)
    end

    # Denormalised from the project, for policy rather than for the data layer.
    # Safe for the reason `DomainRegistration`'s moduledoc records: projects
    # belong to one tenant for life, so this column cannot go stale.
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

      # Enforces the label shape ban at the write. A banned label that reached
      # this table would be a project holding a name the registration's
      # `unique_hostname` index can never let it be addressed on.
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
    # Only the database refuses one of two concurrent claims of one
    # candidate. It stands in for uniqueness over hostnames because the
    # claimable-label shape ban makes label to hostname injective, which
    # `Lagrange.Hosting.Routing.Validations.ClaimableLabel` keeps true.
    identity(:unique_label, [:label])

    # One label per project. Allocating twice returns the held label rather
    # than choosing again, which makes that a guarantee rather than a code
    # path everyone remembers to take.
    identity(:one_label_per_project, [:project_id])
  end
end
