defmodule KitTest.AttributeTenants do
  @moduledoc "Tenant-scoped resources that declare Ash multitenancy and no tenant isolation section."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Order)
    resource(KitTest.Invoice)
    resource(KitTest.Rate)
  end
end

defmodule KitTest.OwnTenant do
  @moduledoc "Keeps a destroy to its tenant, as Postgres does and the Ets data layer does not."
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context),
    do: Ash.Changeset.filter(changeset, tenant_id: changeset.tenant)

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}
end

defmodule KitTest.AttributeRows do
  @moduledoc false
  defmacro __using__(opts) do
    quote do
      use Ash.Resource, domain: unquote(opts[:domain]), data_layer: Ash.DataLayer.Ets

      ets do
        private?(true)
      end

      multitenancy do
        strategy(:attribute)
        attribute(:tenant_id)
        global?(unquote(Keyword.get(opts, :global?, false)))
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, public?: true)
        attribute(:number, :integer, allow_nil?: false, public?: true)
      end

      actions do
        defaults([:read, create: [:number], update: [:number]])

        destroy :destroy do
          primary?(true)
          change(KitTest.OwnTenant)
        end
      end
    end
  end
end

defmodule KitTest.Order do
  @moduledoc false
  use KitTest.AttributeRows, domain: KitTest.AttributeTenants

  actions do
    read :by_number do
      argument(:number, :integer, allow_nil?: false)
    end
  end
end

defmodule KitTest.Invoice do
  @moduledoc false
  use KitTest.AttributeRows, domain: KitTest.AttributeTenants
end

defmodule KitTest.Rate do
  @moduledoc false
  use KitTest.AttributeRows, domain: KitTest.AttributeTenants, global?: true
end

defmodule KitTest.AttributeLeaking do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Order)
    resource(KitTest.LeakyOrder)
  end
end

defmodule KitTest.LeakyOrder do
  @moduledoc "An order whose named read loses the tenant."
  use KitTest.AttributeRows, domain: KitTest.AttributeLeaking

  actions do
    read :everything do
      multitenancy(:bypass)
    end
  end
end

defmodule KitTest.GlobalReads do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Attachment)
    resource(KitTest.StrangersOrder)
    resource(KitTest.LookedUpOrder)
  end
end

defmodule KitTest.Attachment do
  @moduledoc "An attachment whose named read may run without a tenant."
  use KitTest.AttributeRows, domain: KitTest.GlobalReads

  actions do
    read :in_folder do
      multitenancy(:allow_global)
    end
  end
end

defmodule KitTest.StrangersOrder do
  @moduledoc "An order whose read policy admits only another tenant's rows."
  use Ash.Resource,
    domain: KitTest.GlobalReads,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true)
  end

  actions do
    defaults([:read, :create])
  end

  policies do
    policy action_type(:create) do
      authorize_if(always())
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id != ^context(:tenant_id)))
    end
  end
end

defmodule KitTest.LookedUpOrder do
  @moduledoc "An order read by its reference, with a read no actor may run."
  use Ash.Resource,
    domain: KitTest.GlobalReads,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(true)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, public?: true)
    attribute(:ref, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: [:ref]])

    read :by_ref do
      argument(:ref, :string, allow_nil?: false)
      filter(expr(ref == ^arg(:ref)))
    end

    read(:sealed)
  end

  policies do
    policy action(:sealed) do
      forbid_if(always())
    end

    policy always() do
      authorize_if(always())
    end
  end
end

defmodule KitTest.NoTenants do
  @moduledoc "A domain no tenant holds a row of."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Country)
  end
end

defmodule KitTest.Country do
  @moduledoc false
  use Ash.Resource, domain: KitTest.NoTenants, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read, create: []])
  end
end

defmodule KitTest.ReadOnlyTenants do
  @moduledoc "A domain whose resources the proof can seed no row of."
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.Snapshot)
  end
end

defmodule KitTest.Snapshot do
  @moduledoc false
  use Ash.Resource, domain: KitTest.ReadOnlyTenants, data_layer: Ash.DataLayer.Ets

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
  end

  actions do
    read :ungenerable do
      argument(:blob, KitTest.NoGenerator, allow_nil?: false)
    end
  end
end
