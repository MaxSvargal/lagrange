defmodule Mix.Tasks.RuntimeDepEnvUpgradeTest do
  @moduledoc "The kernel upgrader compiles a product's runtime Lagrange dependencies in its environment (`testing/FR-1464`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1, apply_igniter!: 1, assert_unchanged: 1]

  alias Mix.Tasks.LagrangeKernel.Upgrade, as: KernelUpgrade

  @product ~S'''
  defmodule Shop.MixProject do
    use Mix.Project

    def project, do: [app: :shop, version: "0.1.0", deps: deps()]

    defp deps do
      [
        {:lagrange_kernel, path: lagrange("lagrange_kernel"), env: Mix.env()},
        {:lagrange_payments, path: lagrange("lagrange_payments")},
        {:lagrange_billing, "~> 0.1"},
        {:lagrange_storage, "~> 0.1", only: :test},
        {:lagrange_test_kit, path: lagrange("lagrange_test_kit"), only: :test},
        {:req, "~> 0.5"}
      ]
    end

    defp lagrange(package),
      do: Path.join([System.get_env("LAGRANGE_PATH") || "../lagrange", "packages", package])
  end
  '''

  defp upgrade(igniter) do
    step = for {"6abd493d", _} = step <- KernelUpgrade.steps(nil, "old", "new"), do: step
    Lagrange.Product.Upgrade.run(igniter, "old", "new", step)
  end

  defp content(igniter),
    do: igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)

  @tag subject: "testing/FR-1464/S4/the-upgrade-adds-the-option"
  test "a runtime dependency without env: gains it, and one with it is unchanged" do
    igniter = [files: %{"mix.exs" => @product}] |> test_project() |> upgrade()
    mix = content(igniter)

    assert mix =~ ~S|{:lagrange_kernel, path: lagrange("lagrange_kernel"), env: Mix.env()}|
    assert mix =~ ~S|{:lagrange_payments, path: lagrange("lagrange_payments"), env: Mix.env()}|
    assert mix =~ ~S|{:lagrange_billing, "~> 0.1", env: Mix.env()}|
    assert mix =~ ~S|{:lagrange_storage, "~> 0.1", only: :test, env: Mix.env()}|
    assert mix =~ ~S|{:lagrange_test_kit, path: lagrange("lagrange_test_kit"), only: :test}|
    assert mix =~ ~S|{:req, "~> 0.5"}|

    igniter |> apply_igniter!() |> upgrade() |> assert_unchanged()
  end
end
