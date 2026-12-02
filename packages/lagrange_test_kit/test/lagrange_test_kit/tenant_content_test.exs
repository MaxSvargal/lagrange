defmodule KitTest.TenantContentSection do
  @moduledoc false
  @section %Spark.Dsl.Section{
    name: :tenant_content,
    schema: [
      key: [type: :atom],
      kept: [type: :string],
      offboarding: [type: {:one_of, [:platform, :product]}, default: :platform],
      offboarding_reason: [type: :string]
    ]
  }

  use Spark.Dsl.Extension, sections: [@section]
end

defmodule KitTest.ContentRows do
  @moduledoc false
  defmacro __using__(opts) do
    key = Keyword.get(opts, :key, :tenant_id)

    quote do
      use Ash.Resource,
        domain: unquote(opts[:domain]),
        data_layer: Ash.DataLayer.Ets,
        extensions: [KitTest.TenantContentSection]

      multitenancy do
        strategy(:attribute)
        attribute(unquote(key))
      end

      attributes do
        uuid_primary_key(:id)
        attribute(unquote(key), :uuid, allow_nil?: false, public?: true)
      end

      actions do
        defaults([:read])
      end
    end
  end
end

defmodule KitTest.UndeclaredNote do
  @moduledoc false
  use KitTest.ContentRows, domain: KitTest.UndeclaredContent
end

defmodule KitTest.UndeclaredAccountNote do
  @moduledoc false
  use KitTest.ContentRows, domain: KitTest.UndeclaredContent, key: :account_id
end

defmodule KitTest.UndeclaredContent do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.UndeclaredNote)
    resource(KitTest.UndeclaredAccountNote)
  end
end

defmodule KitTest.RemovedNote do
  @moduledoc false
  use KitTest.ContentRows, domain: KitTest.DeclaredContent

  tenant_content do
    key(:tenant_id)
  end
end

defmodule KitTest.OffboardedNote do
  @moduledoc false
  use KitTest.ContentRows, domain: KitTest.DeclaredContent

  tenant_content do
    key(:tenant_id)
    offboarding(:product)
    offboarding_reason("the product's participant removes these rows")
  end
end

defmodule KitTest.DeclaredContent do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(KitTest.RemovedNote)
    resource(KitTest.OffboardedNote)
  end
end

defmodule KitTest.NoPurge do
  @moduledoc false
  def export_recipients(_tenant_id), do: []
end

defmodule KitTest.Purger do
  @moduledoc false
  def purge(_tenant_id), do: :ok
end

defmodule LagrangeTestKit.TenantContentTest do
  @moduledoc "`tenancy/FR-036`: a product's suite holds its tenant resources to the declaration."
  use ExUnit.Case, async: true

  alias LagrangeTestKit.TenantContent

  defp participants(modules) do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, [
      {Lagrange.Tenancy.Lifecycle, participants: modules}
    ])
  end

  @tag scenario: "tenancy/FR-036/S1"
  test "an undeclared tenant resource fails the product's suite" do
    participants([KitTest.Purger])

    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantContent.assert_declared([KitTest.UndeclaredContent])
      end

    assert error.message =~ "KitTest.UndeclaredNote (tenant_id)"
    assert error.message =~ "KitTest.UndeclaredAccountNote (account_id)"
  end

  @tag scenario: "tenancy/FR-036/S2"
  test "product offboarding with no participant to remove it fails" do
    participants([KitTest.NoPurge])

    error =
      assert_raise ExUnit.AssertionError, fn ->
        TenantContent.assert_declared([KitTest.DeclaredContent])
      end

    assert error.message =~ "KitTest.OffboardedNote declares `offboarding :product`"
    refute error.message =~ "KitTest.RemovedNote"
  end

  @tag scenario: "tenancy/FR-036/S3"
  test "a fully declared product passes" do
    participants([KitTest.NoPurge, KitTest.Purger])

    assert TenantContent.assert_declared([KitTest.DeclaredContent]) == :ok
  end
end
