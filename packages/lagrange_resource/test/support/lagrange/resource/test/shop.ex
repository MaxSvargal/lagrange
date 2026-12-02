defmodule Lagrange.Resource.Test.Shop do
  @moduledoc """
  A fixture product with its own tenants and users (`verification/FR-1233`):
  companies are its tenants, users carry a role, and notes belong to a
  company.
  """
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Resource.Test.Shop.Company)
    resource(Lagrange.Resource.Test.Shop.User)
    resource(Lagrange.Resource.Test.Shop.Note)
    resource(Lagrange.Resource.Test.Shop.Ticket)
  end
end

defmodule Lagrange.Resource.Test.Shop.Company do
  @moduledoc false
  use Ash.Resource, domain: Lagrange.Resource.Test.Shop, data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)

    attribute :state, :atom do
      public?(true)
      constraints(one_of: [:active, :suspended])
      default(:active)
    end
  end

  actions do
    defaults([:read, create: [:name, :state], update: [:state]])
  end

  defimpl Ash.ToTenant do
    def to_tenant(%{id: id}, _resource), do: id
  end
end

defmodule Lagrange.Resource.Test.Shop.User do
  @moduledoc false
  use Ash.Resource, domain: Lagrange.Resource.Test.Shop, data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:company_id, :uuid, public?: true, allow_nil?: false)

    attribute :role, :atom do
      public?(true)
      constraints(one_of: [:clerk, :viewer, :auditor])
    end
  end

  actions do
    defaults([:read, create: [:company_id, :role]])
  end
end

defmodule Lagrange.Resource.Test.Shop.SameCompany do
  @moduledoc "The note's company is the actor's."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the note's company is the actor's"

  @impl true
  def match?(%{company_id: company_id}, %{changeset: %Ash.Changeset{} = changeset}, _opts),
    do: Ash.Changeset.get_attribute(changeset, :tenant_id) == company_id

  def match?(_actor, _context, _opts), do: false
end

defmodule Lagrange.Resource.Test.Shop.Note do
  @moduledoc false
  use Ash.Resource,
    domain: Lagrange.Resource.Test.Shop,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:title, :string, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, create: [:tenant_id, :title]])
  end

  policies do
    policy action_type(:create) do
      forbid_unless(Lagrange.Resource.Test.Shop.SameCompany)
      authorize_if(actor_attribute_equals(:role, :clerk))
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end
end

defmodule Lagrange.Resource.Test.Shop.Ticket do
  @moduledoc """
  A ticket whose policy lets a clerk stamp it and whose change forbids a
  clerk; its `:close` policy authorizes every actor.
  """
  use Ash.Resource,
    domain: Lagrange.Resource.Test.Shop,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:closed, :boolean, public?: true, default: false)
  end

  actions do
    defaults([:read])

    update :close do
      accept([])
      change(set_attribute(:closed, true))
    end

    create :stamp do
      accept([:tenant_id])

      change(fn changeset, context ->
        if match?(%{role: :clerk}, context.actor),
          do: Ash.Changeset.add_error(changeset, Ash.Error.Forbidden.Placeholder.exception([])),
          else: changeset
      end)
    end
  end

  policies do
    policy action_type(:create) do
      authorize_if(actor_attribute_equals(:role, :clerk))
    end

    policy action_type(:update) do
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(always())
    end
  end
end

defmodule Lagrange.Resource.Test.Shop.Product do
  @moduledoc """
  The fixture product's module (`verification/FR-1233`): `:clerk` is its
  member, and `:auditor` cannot be built.
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Resource.Test.Shop.{Company, User}

  @impl true
  def tenant(_opts), do: Ash.Seed.seed!(Company, %{name: "company", state: :active})

  @impl true
  def actor(:auditor, _tenant), do: raise("no auditor in this product")
  def actor(kind, tenant), do: Ash.Seed.seed!(User, %{company_id: tenant.id, role: kind})

  @impl true
  def tenant_state(tenant, state), do: Ash.Seed.update!(tenant, %{state: state})

  @impl true
  def actor_kinds, do: [:clerk, :viewer, :auditor]

  @impl true
  def tenant_states, do: [:active, :suspended]

  @impl true
  def member, do: :clerk
end
