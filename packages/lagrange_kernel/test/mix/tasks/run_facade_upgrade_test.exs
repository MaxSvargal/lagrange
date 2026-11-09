defmodule Mix.Tasks.RunFacadeUpgradeTest do
  @moduledoc "The kernel upgrader moves a product's run signals onto the run facade (`engine/FR-547`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1]

  alias Mix.Tasks.LagrangeKernel.Upgrade, as: KernelUpgrade

  @caller """
  defmodule Test.Request do
    alias Lagrange.Engine

    def tell(run_id, name), do: Engine.signal(run_id, name, %{}, authorize?: false)
    def ask(run_id), do: Lagrange.Engine.signal(run_id, :answered, %{"answer" => "yes"}, [])
    def run(run_id), do: Engine.get_run(run_id, authorize?: false)
  end
  """

  @untouched """
  defmodule Test.Router do
    get "/x",
        X,
        :x
  end
  """

  defp upgrade do
    step = for {"2917ace1", _, _} = step <- KernelUpgrade.steps(nil, "old", "new"), do: step

    [files: %{"lib/test/request.ex" => @caller}]
    |> test_project()
    |> Lagrange.Product.Upgrade.run("old", "new", step)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/moves-run-signals-to-the-facade"
  test "a product's engine signal calls move to the run facade, and its other engine calls stay" do
    content =
      upgrade().rewrite |> Rewrite.source!("lib/test/request.ex") |> Rewrite.Source.get(:content)

    assert content =~
             "do: Lagrange.Engine.Port.AgentRuns.signal(run_id, name, %{}, authorize?: false)"

    assert content =~
             ~s|do: Lagrange.Engine.Port.AgentRuns.signal(run_id, :answered, %{"answer" => "yes"}, [])|

    refute content =~ "Engine.signal("
    assert content =~ "def run(run_id), do: Engine.get_run(run_id, authorize?: false)"
  end

  @tag subject: "Lagrange.Product.Upgrade.rename_call/3/leaves-a-file-without-the-call-as-written"
  test "a file that makes no such call keeps its own layout" do
    rewrite =
      [files: %{"lib/test/router.ex" => @untouched}]
      |> test_project()
      |> Lagrange.Product.Upgrade.rename_call(
        {Lagrange.Engine, :signal, 4},
        {Lagrange.Engine.Port.AgentRuns, :signal}
      )
      |> Map.fetch!(:rewrite)

    assert rewrite |> Rewrite.source!("lib/test/router.ex") |> Rewrite.Source.get(:content) ==
             @untouched
  end
end
