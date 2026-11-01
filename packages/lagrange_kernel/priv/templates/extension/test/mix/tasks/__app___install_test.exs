defmodule Mix.Tasks.MyApp.InstallTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  @product """
  defmodule Test.Product do
    use Lagrange.Product
  end
  """

  test "registers the extension in the product, and a second run changes nothing" do
    igniter =
      Igniter.compose_task(
        test_project(files: %{"lib/test/product.ex" => @product}),
        "my_app.install",
        []
      )

    assert_has_patch(igniter, "lib/test/product.ex", """
    + |    extension(MyApp.Extension)
    """)

    igniter
    |> apply_igniter!()
    |> Igniter.compose_task("my_app.install", [])
    |> assert_unchanged()
  end
end
