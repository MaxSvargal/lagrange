defmodule LagrangeWeb.Screen.DeclarationTest do
  @moduledoc "A wrong screen does not compile, naming the screen and the entry (`web-shell/FR-429`)."
  use ExUnit.Case, async: true

  import LagrangeWeb.Test.ScreenCase

  @tag scenario: "web-shell/FR-429/S1"
  test "a screen listing a field its resource lacks fails naming the screen and the field" do
    source = """
    defmodule LagrangeWeb.Test.Screens.Misspelt do
      use LagrangeWeb.Screen, key: :misspelt, area: "Catalog", path: "/catalog/misspelt"

      backpex do
        resource LagrangeWeb.Test.Catalog.Item
        layout {LagrangeWeb.Test.ScreenLayout, :screen}

        fields do
          field :nmae
        end
      end
    end
    """

    error = assert_raise Spark.Error.DslError, fn -> Code.compile_string(source) end
    message = Exception.message(error)

    assert message =~ "LagrangeWeb.Test.Screens.Misspelt"
    assert message =~ ":nmae"
  end

  @tag subject: "LagrangeWeb.Screen/multitenant-resource-refused"
  test "a screen over a tenant-scoped resource fails naming the screen and the reason" do
    source = """
    defmodule LagrangeWeb.Test.Catalog.Tenanted do
      use Ash.Resource,
        domain: LagrangeWeb.Test.Catalog,
        data_layer: AshPostgres.DataLayer,
        validate_domain_inclusion?: false

      postgres do
        table "screen_tenanted"
        repo Lagrange.Platform.TestRepo
      end

      multitenancy do
        strategy :attribute
        attribute :tenant_id
      end

      attributes do
        uuid_primary_key :id
        attribute :name, :string, public?: true
        attribute :tenant_id, :uuid, public?: true
      end

      actions do
        defaults [:read, :destroy, create: [:name], update: [:name]]
      end
    end

    defmodule LagrangeWeb.Test.Screens.Tenanted do
      use LagrangeWeb.Screen, key: :tenanted, area: "Catalog", path: "/catalog/tenanted"

      backpex do
        resource LagrangeWeb.Test.Catalog.Tenanted
        layout {LagrangeWeb.Test.ScreenLayout, :screen}

        fields do
          field :name
        end
      end
    end
    """

    error = assert_raise Spark.Error.DslError, fn -> Code.compile_string(source) end
    message = Exception.message(error)

    assert message =~ "LagrangeWeb.Test.Screens.Tenanted"
    assert message =~ "tenant"
  end

  @tag scenario: "web-shell/FR-429/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "two screens on one path fail naming both", %{tmp_dir: dir} do
    [first, second] = screens(dir, [{:items_a, "/catalog/items"}, {:items_b, "/catalog/items"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag scenario: "web-shell/FR-429/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a path under another screen's path fails naming both", %{tmp_dir: dir} do
    [first, second] =
      screens(dir, [{:items_a, "/catalog/items"}, {:items_b, "/catalog/items/:id"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "two screens sharing a key fail naming both", %{tmp_dir: dir} do
    [first, second] = screens(dir, [{:items, "/catalog/items"}, {:items, "/catalog/goods"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "sibling paths compile", %{tmp_dir: dir} do
    screens(dir, [{:items, "/catalog/items"}, {:itemsets, "/catalog/itemsets"}])
    assert [_, _] = compile_router(dir).__screens__()
  end

  defp screens(dir, declared) do
    n = System.unique_integer([:positive])

    for {{key, path}, i} <- Enum.with_index(declared) do
      module = Module.concat(LagrangeWeb.Test.Screens, "Twin#{n}x#{i}")
      write_screen(dir, module, key: key, area: "Catalog", path: path)
      module
    end
  end

  defp router_error(dir) do
    error = assert_raise CompileError, fn -> compile_router(dir) end
    Exception.message(error)
  end
end
