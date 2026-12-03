defmodule Lagrange.Resource.RecordReferenceTest do
  @moduledoc "`tenancy/FR-037`: a reference is declared by role, not hand-written."
  # protects: tenancy/FR-037, a record_reference entity adds the attributes of its role and nothing else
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
      domain: Lagrange.Resource.RecordReferenceTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource]

    ets do
      private?(true)
    end

    record_reference do
      registry(Lagrange.Resource.RecordReferenceTest.Registry)
      reference(:owner)
    end

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read, create: :*])
    end
  end

  defmodule Label do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.RecordReferenceTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource]

    ets do
      private?(true)
    end

    record_reference do
      registry(Lagrange.Resource.RecordReferenceTest.Registry)
      kind_reference(:owner)
    end

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read, create: :*])
    end
  end

  defmodule Plain do
    @moduledoc false
    use Ash.Resource,
      domain: Lagrange.Resource.RecordReferenceTest.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
    end

    actions do
      defaults([:read, create: :*])
    end
  end

  defp attribute(resource, name), do: Ash.Resource.Info.attribute(resource, name)

  @tag scenario: "tenancy/FR-037/S1"
  test "a reference adds a string kind and a uuid id, and no kind attribute" do
    assert %{type: Ash.Type.String} = attribute(Note, :owner_type)
    assert %{type: Ash.Type.UUID} = attribute(Note, :owner_id)
    assert attribute(Note, :owner_kind) == nil
  end

  @tag scenario: "tenancy/FR-037/S2"
  test "a kind reference adds one attribute" do
    assert %{type: Ash.Type.String} = attribute(Label, :owner_kind)
    assert attribute(Label, :owner_type) == nil
    assert attribute(Label, :owner_id) == nil
  end

  @tag subject: "tenancy/FR-037/a-resource-with-no-section-is-unchanged"
  test "a resource with no section is unchanged" do
    assert Enum.map(Ash.Resource.Info.attributes(Plain), & &1.name) == [:id]
    assert Lagrange.Resource.RecordReference.references(Plain) == []
  end
end
