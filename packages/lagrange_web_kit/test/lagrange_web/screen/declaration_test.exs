defmodule LagrangeWeb.Screen.DeclarationTest do
  @moduledoc "A wrong screen does not compile, naming the screen and the entry (`web-shell/FR-417`)."
  use ExUnit.Case, async: true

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
end
