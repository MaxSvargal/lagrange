defmodule KitTest.Isolation do
  @moduledoc false
  @section %Spark.Dsl.Section{
    name: :tenant_isolation,
    schema: [isolated?: [type: {:in, [true, false, :by_check]}]]
  }

  use Spark.Dsl.Extension, sections: [@section]
end

defmodule KitTest.Isolated do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Kept)
    resource(KitTest.Unseedable)
    resource(KitTest.Ungenerable)
  end
end

defmodule KitTest.Leaking do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Leaky)
  end
end

defmodule KitTest.TenantRows do
  @moduledoc false
  defmacro __using__(opts) do
    section =
      if Keyword.get(opts, :section, true) do
        quote do
          tenant_isolation do
            isolated?(true)
          end
        end
      end

    quote do
      use Ash.Resource,
        domain: unquote(opts[:domain]),
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [KitTest.Isolation]

      ets do
        private?(true)
      end

      unquote(section)

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
        global?(unquote(Keyword.get(opts, :global?, false)))
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true)
      end
    end
  end
end

defmodule KitTest.Kept do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Isolated

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.Leaky do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Leaking

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])

    read :everything do
      multitenancy(:bypass)
    end
  end

  policies do
    bypass action(:everything) do
      authorize_if(always())
    end

    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.Unseedable do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Isolated

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:title])
      validate(fn _changeset, _context -> {:error, field: :title, message: "is never valid"} end)
    end
  end

  policies do
    policy always() do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.NoGenerator do
  @moduledoc false
  use Ash.Type

  @impl true
  def storage_type(_constraints), do: :string

  @impl true
  def cast_input(value, _constraints), do: {:ok, value}

  @impl true
  def cast_stored(value, _constraints), do: {:ok, value}

  @impl true
  def dump_to_native(value, _constraints), do: {:ok, value}
end

defmodule KitTest.Ungenerable do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Isolated

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:title])
      argument(:blob, KitTest.NoGenerator, allow_nil?: false)
    end
  end

  policies do
    policy always() do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.RawLeaking do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.RawLeaky)
  end
end

defmodule KitTest.SetTenant do
  @moduledoc false
  use Ash.Resource.Change

  def set(nil), do: :ok

  def set(tenant),
    do:
      KitTest.Repo.query!("SELECT set_config($1, $2, true)", [
        LagrangeTestKit.TenantIsolation.settings().setting,
        tenant
      ])

  @impl true
  def change(changeset, _opts, _context) do
    set(changeset.tenant)
    changeset
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end

defmodule KitTest.SetReadTenant do
  @moduledoc false
  use Ash.Resource.Preparation

  @impl true
  def prepare(query, _opts, _context) do
    KitTest.SetTenant.set(query.tenant)
    query
  end
end

defmodule KitTest.RawRead do
  @moduledoc false
  use Ash.Resource.ManualRead

  @policies """
  SELECT bool_and(c.relrowsecurity), bool_and(c.relforcerowsecurity)
  FROM pg_class c
  WHERE c.relname = $1
  """

  @impl true
  def read(query, _data_layer_query, _opts, _context) do
    table = AshPostgres.DataLayer.Info.table(query.resource)
    %{rows: [[enabled, forced]]} = KitTest.Repo.query!(@policies, [table])
    send(self(), {:row_level_security, enabled, forced})

    %{rows: rows} =
      KitTest.Repo.query!(~s{SELECT id::text, tenant_id::text, title FROM "#{table}"})

    {:ok,
     Enum.map(rows, fn [id, tenant_id, title] ->
       struct(query.resource, id: id, tenant_id: tenant_id, title: title)
     end)}
  end
end

defmodule KitTest.RawRows do
  @moduledoc false
  defmacro __using__(opts) do
    quote do
      use Ash.Resource,
        domain: unquote(opts[:domain]),
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [KitTest.Isolation]

      postgres do
        table(unquote(opts[:table]))
        repo(KitTest.Repo)
        migrate?(false)
      end

      tenant_isolation do
        isolated?(true)
      end

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true)
      end

      preparations do
        prepare(KitTest.SetReadTenant)
      end

      changes do
        change(KitTest.SetTenant)
      end

      actions do
        defaults([:read, :destroy, create: [:title], update: [:title]])

        unquote(
          if Keyword.get(opts, :raw_read, true) do
            quote do
              read :everything do
                manual(KitTest.RawRead)
              end
            end
          end
        )
      end

      policies do
        unquote(
          if Keyword.get(opts, :raw_read, true) do
            quote do
              bypass action(:everything) do
                authorize_if(always())
              end
            end
          end
        )

        policy action_type(:create) do
          authorize_if(always())
        end

        policy action_type([:read, :update, :destroy]) do
          authorize_if(expr(^ref(:tenant_id) == ^context(:tenant_id)))
        end
      end
    end
  end
end

defmodule KitTest.RawLeaky do
  @moduledoc false
  use KitTest.RawRows, domain: KitTest.RawLeaking, table: "kit_isolated_rows"
end

defmodule KitTest.NamedLeaking do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.NamedLeaky)
  end
end

defmodule KitTest.NamedLeaky do
  @moduledoc false
  use KitTest.RawRows, domain: KitTest.NamedLeaking, table: "kit_named_rows"
end

defmodule KitTest.ForcedKeeping do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.ForcedKept)
  end
end

defmodule KitTest.ForcedKept do
  @moduledoc false
  use KitTest.RawRows, domain: KitTest.ForcedKeeping, table: "kit_isolated_rows", raw_read: false
end

defmodule KitTest.TenantReads do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Numbered)
    resource(KitTest.Shared)
  end
end

defmodule KitTest.Numbered do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.TenantReads

  actions do
    defaults([:read, create: [:title]])

    read :by_number do
      argument(:number, :integer, allow_nil?: false)
    end
  end
end

defmodule KitTest.Shared do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.TenantReads,
    data_layer: Ash.DataLayer.Ets,
    extensions: [KitTest.Isolation]

  ets do
    private?(true)
  end

  tenant_isolation do
    isolated?(true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    global?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true)
  end

  actions do
    defaults([:read, :create])
  end
end

defmodule KitTest.Attributed do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.AttributeKept)
    resource(KitTest.AttributeShared)
    resource(KitTest.AttributeNumbered)
  end
end

defmodule KitTest.AttributeKept do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Attributed, section: false

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.AttributeShared do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Attributed, section: false, global?: true

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.AttributeNumbered do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Attributed, section: false

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])

    read :by_number do
      argument(:number, :integer, allow_nil?: false)
    end
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.AttributedLeaking do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.AttributeLeaky)
  end
end

defmodule KitTest.AttributeLeaky do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.AttributedLeaking, section: false

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])

    read :everything do
      multitenancy(:bypass)
    end
  end

  policies do
    bypass action(:everything) do
      authorize_if(always())
    end

    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.Untenanted do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Plain)
  end
end

defmodule KitTest.Plain do
  @moduledoc false
  use Ash.Resource,
    domain: KitTest.Untenanted,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
  end

  actions do
    defaults([:read, create: [:title]])
  end
end

defmodule KitTest.Deadlines do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Hold)
  end
end

defmodule KitTest.Hold do
  @moduledoc false
  use KitTest.TenantRows, domain: KitTest.Deadlines

  attributes do
    attribute(:hold_until, :utc_datetime_usec, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read])

    create :hold do
      accept([:title, :hold_until])
    end

    read :open_until do
      argument(:now, :utc_datetime_usec, allow_nil?: false)
      multitenancy(:allow_global)
      filter(expr(hold_until <= ^arg(:now)))

      prepare(fn query, _context ->
        send(self(), {:open_until, query.tenant, Ash.Query.get_argument(query, :now)})
        query
      end)
    end
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end
end
