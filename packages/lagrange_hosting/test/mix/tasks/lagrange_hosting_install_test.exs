defmodule Mix.Tasks.LagrangeHosting.InstallTest do
  @moduledoc "`mix lagrange_hosting.install` registers hosting once (`platform/FR-074`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  @product """
  defmodule Test.Product do
    use Lagrange.Product

    identity do
      name("Test")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
    end
  end
  """

  @tag subject: "Mix.Tasks.LagrangeHosting.Install/registers-hosting-once-and-names-the-port"
  test "registers hosting, names the port to add, and changes nothing a second time" do
    igniter =
      test_project(files: %{"lib/test/product.ex" => @product})
      |> Igniter.compose_task("lagrange_hosting.install", [])
      |> assert_has_patch("lib/test/product.ex", """
      + |    extension(Lagrange.Hosting.Extension)
      """)
      |> assert_has_notice(&(&1 =~ "options: [product: MyProduct.HostingPort]"))

    igniter
    |> apply_igniter!()
    |> Igniter.compose_task("lagrange_hosting.install", [])
    |> assert_unchanged()
  end
end
