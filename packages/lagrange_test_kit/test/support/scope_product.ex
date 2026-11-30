defmodule KitTest.ScopeProduct do
  @moduledoc "A product module of two tenant states and two actor kinds (`testing/FR-1269`)."

  def tenant(_opts), do: %{id: Ash.UUID.generate(), state: :open}
  def tenant_state(tenant, state), do: %{tenant | state: state}
  def actor(kind, tenant) when kind in [:owner, :clerk], do: %{role: kind, tenant_id: tenant.id}
  def actor_kinds, do: [:owner, :clerk]
  def tenant_states, do: [:open, :closed]
  def member, do: :clerk
  def scope(tenant, actor), do: %{tenant: tenant.id, actor: actor}

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Card do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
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
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:title, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read])

      for name <- [:open, :owner_only, :nobody] do
        create name do
          accept([:title])
        end
      end
    end

    policies do
      policy action(:open) do
        authorize_if(always())
      end

      policy action(:owner_only) do
        authorize_if(actor_attribute_equals(:role, :owner))
      end

      policy action(:nobody) do
        forbid_if(always())
      end

      policy action_type(:read) do
        authorize_if(always())
      end
    end
  end
end
