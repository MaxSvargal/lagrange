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

  defp mix(releases) do
    """
    defmodule Test.MixProject do
      use Mix.Project

      def project do
        [app: :test, version: "0.1.0", releases: releases()]
      end

      defp releases do
        #{releases}
      end
    end
    """
  end

  defp source(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  @tag subject: "hosting/FR-009/S2"
  test "the install step adds the sandbox boot once" do
    files = %{
      "lib/test/product.ex" => @product,
      "mix.exs" => mix("[test: [steps: [:assemble]]]")
    }

    igniter =
      test_project(files: files)
      |> Igniter.compose_task("lagrange_hosting.install", [])
      |> apply_igniter!()
      |> Igniter.compose_task("lagrange_hosting.install", [])
      |> Igniter.include_existing_file("mix.exs")

    assert_unchanged(igniter, "mix.exs")

    assert source(igniter, "mix.exs") =~
             "steps: [:assemble, &Lagrange.Hosting.Release.sandbox_boot/1]"

    refute Enum.any?(igniter.notices, &(&1 =~ "sandbox_boot"))
  end

  @tag subject: "Mix.Tasks.LagrangeHosting.Install/a-release-with-no-steps-gets-a-notice"
  test "a release with no steps list is named in a notice" do
    files = %{
      "lib/test/product.ex" => @product,
      "mix.exs" => mix("[test: []]")
    }

    igniter =
      test_project(files: files)
      |> Igniter.compose_task("lagrange_hosting.install", [])
      |> assert_has_notice(&(&1 =~ "&Lagrange.Hosting.Release.sandbox_boot/1"))

    assert source(igniter, "mix.exs") =~ "[test: []]"
  end
end
