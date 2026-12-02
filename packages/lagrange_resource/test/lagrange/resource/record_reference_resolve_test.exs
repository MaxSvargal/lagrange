defmodule Lagrange.Resource.RecordReferenceResolveTest do
  @moduledoc "`tenancy/FR-039`: a reference opens only inside its company and rights."
  # protects: tenancy/FR-039, every refusal to open a reference gives one answer and the log names no id
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Resource.Reference

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Customer do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.RecordReferenceResolveTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [Lagrange.Resource]

    ets do
      private?(true)
    end

    tenant_isolation do
      isolated?(:by_check)
      reason("attribute multitenancy filters every read to the scope's tenant")
    end

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end

    attributes do
      uuid_primary_key(:id)

      attribute :tenant_id, :uuid do
        allow_nil?(false)
        public?(true)
      end
    end

    actions do
      defaults([:read, :destroy, create: []])
    end

    policies do
      policy action_type(:read) do
        authorize_if(actor_attribute_equals(:reads_customers, true))
      end

      policy action_type([:create, :destroy]) do
        authorize_if(always())
      end
    end
  end

  defmodule Registry do
    @moduledoc false
    @behaviour Lagrange.Resource.Reference.Registry
    @impl true
    def kinds, do: ["customer"]
    @impl true
    def resource("customer"), do: Lagrange.Resource.RecordReferenceResolveTest.Customer
    def resource(_kind), do: nil
  end

  @reader %{reads_customers: true}
  @stranger %{reads_customers: false}

  setup do
    tenant_a = Ash.UUID.generate()
    tenant_b = Ash.UUID.generate()

    customer =
      Customer
      |> Ash.Changeset.for_create(:create, %{}, tenant: tenant_a)
      |> Ash.create!(authorize?: false)

    %{customer: customer, tenant_a: tenant_a, tenant_b: tenant_b}
  end

  defp resolve(kind, id, actor, tenant),
    do: Reference.resolve(kind, id, registry: Registry, actor: actor, tenant: tenant)

  @tag scenario: "tenancy/FR-039/S1"
  test "a target in the tenant opens", %{customer: customer, tenant_a: tenant_a} do
    assert {:ok, %Customer{id: id}} = resolve("customer", customer.id, @reader, tenant_a)
    assert id == customer.id
  end

  @tag scenario: "tenancy/FR-039/S2"
  test "four refusals look alike and the log names no id",
       %{customer: customer, tenant_a: tenant_a, tenant_b: tenant_b} do
    deleted =
      Customer
      |> Ash.Changeset.for_create(:create, %{}, tenant: tenant_a)
      |> Ash.create!(authorize?: false)

    Ash.destroy!(deleted, authorize?: false, tenant: tenant_a)

    log =
      capture_log(fn ->
        results = [
          resolve("customer", customer.id, @reader, tenant_b),
          resolve("customer", customer.id, @stranger, tenant_a),
          resolve("customer", deleted.id, @reader, tenant_a),
          resolve("ghost", customer.id, @reader, tenant_a)
        ]

        send(self(), {:results, results})
      end)

    assert_received {:results, results}
    assert results == List.duplicate({:error, :not_found}, 4)
    refute log =~ customer.id
    refute log =~ deleted.id
  end
end
