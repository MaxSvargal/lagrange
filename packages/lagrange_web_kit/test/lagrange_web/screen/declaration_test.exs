defmodule LagrangeWeb.Screen.DeclarationTest do
  @moduledoc "A wrong screen does not compile, naming the screen and the entry (`web-shell/FR-417`)."
  use ExUnit.Case, async: true

  import LagrangeWeb.Test.ScreenCase

  @tag scenario: "web-shell/FR-417/S1"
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

  @tag scenario: "web-shell/FR-417/S2"
  @tag :tmp_dir
  test "two screens on one path fail naming both", %{tmp_dir: dir} do
    [first, second] = screens(dir, [{:items_a, "/catalog/items"}, {:items_b, "/catalog/items"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag scenario: "web-shell/FR-417/S2"
  @tag :tmp_dir
  test "a path under another screen's path fails naming both", %{tmp_dir: dir} do
    [first, second] =
      screens(dir, [{:items_a, "/catalog/items"}, {:items_b, "/catalog/items/:id"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag :tmp_dir
  test "two screens sharing a key fail naming both", %{tmp_dir: dir} do
    [first, second] = screens(dir, [{:items, "/catalog/items"}, {:items, "/catalog/goods"}])

    message = router_error(dir)
    assert message =~ inspect(first)
    assert message =~ inspect(second)
  end

  @tag :tmp_dir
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
