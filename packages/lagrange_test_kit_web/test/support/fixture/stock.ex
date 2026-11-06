defmodule Lagrange.TestKitWeb.Fixture.Stock do
  @moduledoc "The fixture product's stock: crates their owner alone may archive (`testing/FR-1013`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.TestKitWeb.Fixture.Stock.Crate)
  end

  @doc "Seeds a crate and the two actors the `:screen` suite runs its action as."
  def seed(_screen_key, _action) do
    owner = person()
    crate = Ash.Seed.seed!(__MODULE__.Crate, %{label: "Crate 7", owner_id: owner.id})
    %{record: crate, allowed: owner, refused: person()}
  end

  defp person do
    {user, _password} = Lagrange.Platform.TestSupport.Generators.Accounts.user()
    Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})
  end
end

defmodule Lagrange.TestKitWeb.Fixture.Stock.Crate do
  @moduledoc "A crate; archiving it is refused to anyone but its owner."
  use Ash.Resource,
    domain: Lagrange.TestKitWeb.Fixture.Stock,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table("surface_crates")
    repo(Lagrange.Platform.TestRepo)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string, allow_nil?: false, public?: true)
    attribute(:owner_id, :uuid, public?: true)
    attribute(:archived, :boolean, allow_nil?: false, default: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:label, :owner_id], update: [:label]])

    update :archive do
      change(set_attribute(:archived, true))
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(always())
    end

    policy action([:create, :update, :destroy]) do
      authorize_if(expr(owner_id == ^actor(:id)))
    end

    policy action(:archive) do
      forbid_if(expr(owner_id != ^actor(:id)))
      authorize_if(actor_present())
    end
  end
end
