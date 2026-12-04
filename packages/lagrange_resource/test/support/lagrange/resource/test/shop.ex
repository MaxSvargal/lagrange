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
    resource(Lagrange.Resource.Test.Shop.Memo)
    resource(Lagrange.Resource.Test.Shop.Scrap)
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

defmodule Lagrange.Resource.Test.Shop.Sku do
  @moduledoc "A stock code whose `checksum` constraint the test kit cannot break."
  use Ash.Type

  @impl true
  def storage_type(_constraints), do: :string

  @impl true
  def constraints, do: [checksum: [type: :boolean, default: false]]

  @impl true
  def cast_input(nil, _constraints), do: {:ok, nil}
  def cast_input(value, _constraints) when is_binary(value), do: {:ok, value}
  def cast_input(_value, _constraints), do: :error

  @impl true
  def cast_stored(value, constraints), do: cast_input(value, constraints)

  @impl true
  def dump_to_native(value, constraints), do: cast_input(value, constraints)

  @impl true
  def generator(_constraints), do: StreamData.constant("SKU-1")
end

defmodule Lagrange.Resource.Test.Shop.Memo do
  @moduledoc """
  A memo with constraints, enforced identities and actions that keep or
  lose what they accept: `:create_truncating` swallows a too-long title,
  `:update_dropping` drops the note.
  """
  use Ash.Resource,
    domain: Lagrange.Resource.Test.Shop,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:title, :string, public?: true, allow_nil?: false, constraints: [max_length: 80])
    attribute(:note, :string, public?: true)
    attribute(:code, :string, public?: true)
  end

  identities do
    identity(:unique_title, [:title], pre_check_with: Lagrange.Resource.Test.Shop)
    identity(:unique_code, [:code], pre_check_with: Lagrange.Resource.Test.Shop)
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:tenant_id, :title, :note, :code])
      argument(:sku, Lagrange.Resource.Test.Shop.Sku, constraints: [checksum: true])
    end

    create :create_truncating do
      accept([:tenant_id, :title, :note, :code])

      change(fn changeset, _context ->
        case Map.get(changeset.params, :title) do
          title when is_binary(title) and byte_size(title) > 80 ->
            %{changeset | errors: [], valid?: true}
            |> Ash.Changeset.force_change_attribute(:title, binary_part(title, 0, 80))

          _title ->
            changeset
        end
      end)
    end

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:title, :note])
    end

    update :update_dropping do
      require_atomic?(false)
      accept([:title, :note])

      change(fn changeset, _context ->
        %{changeset | attributes: Map.delete(changeset.attributes, :note)}
      end)
    end
  end
end

defmodule Lagrange.Resource.Test.Shop.Scrap do
  @moduledoc "A scrap whose create suffixes the title, so `unique_title` never collides."
  use Ash.Resource,
    domain: Lagrange.Resource.Test.Shop,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true, allow_nil?: false)
    attribute(:title, :string, public?: true, allow_nil?: false)
    attribute(:code, :string, public?: true)
  end

  identities do
    identity(:unique_title, [:title], pre_check_with: Lagrange.Resource.Test.Shop)
    identity(:unique_code, [:code], pre_check_with: Lagrange.Resource.Test.Shop)
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:tenant_id, :title, :code])

      change(fn changeset, _context ->
        title = Ash.Changeset.get_attribute(changeset, :title)
        suffix = System.unique_integer([:positive])
        Ash.Changeset.force_change_attribute(changeset, :title, "#{title}-#{suffix}")
      end)
    end
  end
end

defmodule Lagrange.Resource.Test.Shop.Product do
  @moduledoc """
  The fixture product's module (`verification/FR-1233`): `:clerk` is its
  member, and `:auditor` cannot be built. It ships `en` and `ru`; the `ru`
  catalogue lacks the required-field message (`verification/FR-1235`).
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

  @catalogue %{
    "ru" => %{"length must be less than or equal to %{max}" => "dlina ne bolee %{max}"}
  }

  @impl true
  def locales, do: ["en", "ru"]

  @impl true
  def translate(locale, msgid, bindings) do
    case get_in(@catalogue, [locale, msgid]) do
      nil ->
        {:default, msgid}

      text ->
        {:ok,
         Enum.reduce(bindings, text, fn {k, v}, t ->
           String.replace(t, "%{#{k}}", to_string(v))
         end)}
    end
  end
end
