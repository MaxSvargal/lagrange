defmodule KitTest.World do
  @moduledoc "Accounts and tenancy of a product whose world the kit builds (`testing/FR-1270`)."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.World.Firm)
    resource(KitTest.World.Person)
  end

  defmodule Repo do
    @moduledoc false
    use AshPostgres.Repo, otp_app: :lagrange_test_kit, warn_on_missing_ash_functions?: false

    @impl true
    def installed_extensions, do: []
    @impl true
    def min_pg_version, do: %Version{major: 16, minor: 0, patch: 0}

    @impl true
    def init(_context, config),
      do: {:ok, Keyword.merge(config, Process.get(__MODULE__, []))}
  end

  defmodule Firm do
    @moduledoc false
    use Ash.Resource, domain: KitTest.World, data_layer: AshPostgres.DataLayer

    postgres do
      table("world_firms")
      repo(KitTest.World.Repo)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:state, :atom, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: [:state], update: [:state]])
    end
  end

  defmodule Person do
    @moduledoc false
    use Ash.Resource, domain: KitTest.World, data_layer: AshPostgres.DataLayer

    postgres do
      table("world_people")
      repo(KitTest.World.Repo)
    end

    multitenancy do
      strategy(:attribute)
      attribute(:firm_id)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:firm_id, :uuid, allow_nil?: false, public?: true)
      attribute(:role, :atom, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, :destroy, create: [:role], update: [:role]])
    end
  end

  @doc "The tables a migration of this product makes, in the database `repo` is on."
  def migrate!(repo) do
    for sql <- [
          "CREATE TABLE world_firms (id uuid PRIMARY KEY, state text NOT NULL)",
          "CREATE TABLE world_people (id uuid PRIMARY KEY, firm_id uuid NOT NULL, role text NOT NULL)"
        ],
        do: repo.query!(sql)
  end
end

defmodule KitTest.WorldProduct do
  @moduledoc "Two tenant states and two actor kinds, written through `KitTest.World`."

  alias KitTest.World.{Firm, Person}

  def tenant(_opts), do: Ash.create!(Firm, %{state: :open})
  def tenant_state(firm, :open), do: firm
  def tenant_state(firm, :closed), do: Ash.update!(firm, %{state: :closed})
  def actor(kind, firm), do: Ash.create!(Person, %{role: kind}, tenant: firm.id)
  def actor_kinds, do: [:owner, :clerk]
  def tenant_states, do: [:open, :closed]
  def member, do: :clerk
end
