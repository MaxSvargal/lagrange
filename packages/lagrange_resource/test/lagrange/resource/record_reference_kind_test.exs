defmodule Lagrange.Resource.RecordReferenceKindTest do
  @moduledoc "`tenancy/FR-038`: a reference's kind is one the registry knows."
  # protects: tenancy/FR-038, a write naming a kind the registry does not list is refused on the kind's field
  use ExUnit.Case, async: true

  defmodule Registry do
    @moduledoc false
    @behaviour Lagrange.Resource.Reference.Registry
    @impl true
    def kinds, do: ["customer"]
    @impl true
    def resource(_kind), do: nil
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Note do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.RecordReferenceKindTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource]

    ets do
      private?(true)
    end

    record_reference do
      registry(Lagrange.Resource.RecordReferenceKindTest.Registry)
      reference(:owner)
    end

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read, create: :*, update: :*])
    end
  end

  defp create(kind) do
    Note
    |> Ash.Changeset.for_create(:create, %{owner_type: kind, owner_id: Ash.UUID.generate()})
    |> Ash.create(authorize?: false)
  end

  @tag scenario: "tenancy/FR-038/S1"
  test "an unknown kind is refused on the kind's attribute" do
    assert {:error, %Ash.Error.Invalid{errors: errors}} = create("invoice")
    assert Enum.any?(errors, &(&1.field == :owner_type))
  end

  @tag scenario: "tenancy/FR-038/S2"
  test "a known kind is written" do
    assert {:ok, %{owner_type: "customer"}} = create("customer")
  end

  @tag subject: "tenancy/FR-038/an-update-to-an-unknown-kind-is-refused"
  test "an update to an unknown kind is refused" do
    {:ok, note} = create("customer")

    assert {:error, %Ash.Error.Invalid{errors: errors}} =
             note
             |> Ash.Changeset.for_update(:update, %{owner_type: "invoice"})
             |> Ash.update(authorize?: false)

    assert Enum.any?(errors, &(&1.field == :owner_type))
  end
end
