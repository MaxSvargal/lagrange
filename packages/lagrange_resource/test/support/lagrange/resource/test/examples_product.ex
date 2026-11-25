defmodule Lagrange.Resource.Test.ExamplesProduct.Domain do
  @moduledoc "The fixture product's own tenants and users (`verification/FR-1233`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule Lagrange.Resource.Test.ExamplesProduct.Company do
  @moduledoc "The fixture product's tenant: a company in a state."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.ExamplesProduct.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)

    attribute(:state, :atom,
      allow_nil?: false,
      default: :active,
      public?: true,
      constraints: [one_of: [:active, :suspended]]
    )
  end

  actions do
    defaults([:read, create: [:name, :state], update: [:state]])
  end
end

defmodule Lagrange.Resource.Test.ExamplesProduct.Clerk do
  @moduledoc "The fixture product's user: a person of one company, in one role."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.ExamplesProduct.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:company_id, :uuid, allow_nil?: false, public?: true)
    attribute(:role, :atom, allow_nil?: false, public?: true)
    attribute(:company_state, :atom, allow_nil?: false, default: :active, public?: true)
  end

  actions do
    defaults([:read, create: [:company_id, :role, :company_state]])
  end
end

defmodule Lagrange.Resource.Test.ExamplesProduct.Scope do
  @moduledoc "The fixture product's scope: its company's id as the tenant, and the clerk."
  defstruct [:company, :actor]

  defimpl Ash.Scope.ToOpts do
    def get_actor(%{actor: actor}), do: {:ok, actor}
    def get_tenant(%{company: %{id: id}}), do: {:ok, id}
    def get_context(%{company: company}), do: {:ok, %{company_state: company.state}}
    def get_tracer(_scope), do: :error
    def get_authorize?(_scope), do: :error
  end
end

defmodule Lagrange.Resource.Test.ExamplesProduct do
  @moduledoc """
  A product whose tenants and users are its own resources, its member a
  `:clerk` (`verification/FR-1233/S1`). Kinds `:clerk`, `:viewer` and
  `:owner`; tenant states `:active` and `:suspended`.
  """
  @behaviour Lagrange.Examples.Product

  alias Lagrange.Resource.Test.ExamplesProduct.{Clerk, Company, Scope}

  @impl true
  def tenant(_opts),
    do: Ash.Seed.seed!(Company, %{name: "company-#{System.unique_integer([:positive])}"})

  @impl true
  def actor(kind, company) when kind in [:clerk, :viewer, :owner],
    do: Ash.Seed.seed!(Clerk, %{company_id: company.id, role: kind, company_state: company.state})

  def actor(kind, _company), do: raise(ArgumentError, "no #{inspect(kind)} in this product")

  @impl true
  def tenant_state(company, state), do: Ash.Seed.update!(company, %{state: state})

  @impl true
  def actor_kinds, do: [:clerk, :viewer, :owner]

  @impl true
  def tenant_states, do: [:active, :suspended]

  @impl true
  def member, do: :clerk

  @impl true
  def scope(company, actor), do: %Scope{company: company, actor: actor}

  @impl true
  def probe_tenant, do: %Company{id: Ash.UUID.generate(), name: "probe", state: :active}
end

defmodule Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow do
  @moduledoc "A clerk or owner may write a row of their own active company."
  use Ash.Policy.SimpleCheck

  def describe(_opts), do: "a writing actor of the row's own active company"

  def match?(%{role: role, company_id: company, company_state: :active}, %{changeset: cs}, _opts)
      when role in [:clerk, :owner],
      do: Ash.Changeset.get_attribute(cs, :tenant_id) == company

  def match?(_actor, _context, _opts), do: false
end
