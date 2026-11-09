defmodule Lagrange.Product.Upgrade.EngineEntryTest do
  @moduledoc """
  `engine/FR-574`: the upgrader moves a product's calls of the removed
  `Lagrange.Engine` entries onto their public homes and names each site.
  """
  # protects: engine/FR-574/S3 - an old signal call reads Lagrange.Engine.Flow.signal/4,
  # its notice names the file and line, and the rewritten module compiles.
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1]

  @approval """
  defmodule Test.EngineEntry.Approval do
    def approve(run_id) do
      Lagrange.Engine.signal(run_id, :approved, %{}, [])
    end
  end
  """

  @reads """
  defmodule Test.EngineEntry.Reads do
    alias Lagrange.Engine

    def output(stage), do: Engine.stage_product(stage, :output)
    def loaded(stages), do: stages |> Engine.load_stage_products()
    def outputs(ids), do: Engine.stage_products_of(ids, :output)
    def environment(run), do: Engine.run_environment_id(run)
    def at, do: Engine.now()
  end
  """

  defp upgrade(files) do
    [files: files]
    |> test_project()
    |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
  end

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  defp notices(igniter, path),
    do: igniter.notices |> Enum.reverse() |> Enum.filter(&String.starts_with?(&1, path <> ":"))

  @tag scenario: "engine/FR-574/S3"
  test "an old signal call reads the flow entry, is named by file and line, and compiles" do
    igniter = upgrade(%{"lib/test/approval.ex" => @approval})
    content = content(igniter, "lib/test/approval.ex")

    assert content =~ "Lagrange.Engine.Flow.signal(run_id, :approved, %{}, [])"
    refute content =~ "Lagrange.Engine.signal("

    assert [notice] = notices(igniter, "lib/test/approval.ex")
    assert notice =~ ~r/\Alib\/test\/approval\.ex:3 /
    assert notice =~ "Lagrange.Engine.Flow.signal/4"

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert [{Test.EngineEntry.Approval, _binary}] = Code.compile_string(content)
    end)

    :code.purge(Test.EngineEntry.Approval)
    :code.delete(Test.EngineEntry.Approval)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/moves-the-engine-delegates"
  test "the engine's removed delegates move to their public modules, piped calls too" do
    igniter = upgrade(%{"lib/test/reads.ex" => @reads})
    content = content(igniter, "lib/test/reads.ex")

    assert content =~ "Lagrange.Engine.StageProducts.get(stage, :output)"
    assert content =~ "stages |> Lagrange.Engine.StageProducts.load()"
    assert content =~ "Lagrange.Engine.StageProducts.of(ids, :output)"
    assert content =~ "Lagrange.Engine.RunWorkspace.environment_id(run)"
    assert content =~ "Lagrange.Engine.Clock.now()"
    assert length(notices(igniter, "lib/test/reads.ex")) == 5
  end
end
