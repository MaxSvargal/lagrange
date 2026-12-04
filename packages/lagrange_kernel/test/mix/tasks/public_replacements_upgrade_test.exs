defmodule Mix.Tasks.PublicReplacementsUpgradeTest do
  @moduledoc "The kernel upgrader moves a product's calls of four internals onto their public replacements."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1]

  alias Mix.Tasks.LagrangeKernel.Upgrade, as: KernelUpgrade

  @caller """
  defmodule Test.Boot do
    def channels, do: Lagrange.Product.Info.channels(Test.Product)
    def templates, do: Lagrange.Platform.Release.Template.files()
    def check, do: Lagrange.Platform.Application.verify!()
    def sweep, do: %{} |> Lagrange.Engine.Workers.RunReconcileWorker.new() |> Oban.insert()
  end
  """

  defp upgrade do
    step = for {"b3e57c84", _, _} = step <- KernelUpgrade.steps(nil, "old", "new"), do: step

    [files: %{"lib/test/boot.ex" => @caller}]
    |> test_project()
    |> Lagrange.Product.Upgrade.run("old", "new", step)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/moves-internals-to-public-replacements"
  test "the channel and template calls move to the public ones, and the other two are named" do
    igniter = upgrade()

    content =
      igniter.rewrite |> Rewrite.source!("lib/test/boot.ex") |> Rewrite.Source.get(:content)

    assert content =~ ~r/do: Lagrange\.Product\.channels\(Test\.Product, \[?all: true\]?\)/
    assert content =~ "do: Lagrange.Platform.Release.template_files()"
    refute content =~ "Product.Info"
    refute content =~ "Template.files"

    assert Enum.any?(igniter.notices, &(&1 =~ "Lagrange.Platform.Application.verify!/0"))
    assert Enum.any?(igniter.notices, &(&1 =~ "Lagrange.Engine.Runs.reconcile/1"))
  end
end
