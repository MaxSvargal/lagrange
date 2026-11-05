defmodule Lagrange.Product.IgniterRenameFunctionTest do
  @moduledoc """
  Why `Lagrange.Product.Upgrade.rename_call/4` exists: Igniter's own
  `rename_function` renames no call once every Elixir file is included, as
  the upgrade includes them. This test fails the day Igniter does rename,
  and says to drop the workaround then.
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # guards: Lagrange.Product.Upgrade.rename_call/4 -- the workaround names the test that ends it

  import Igniter.Test, only: [test_project: 1]

  @caller """
  defmodule Test.Request do
    alias Lagrange.Engine

    def tell(run_id), do: Engine.signal(run_id, :go, %{}, [])
    def ask(run_id), do: Lagrange.Engine.signal(run_id, :ask, %{}, [])
  end
  """

  @fixed "Igniter renames after include-all now: drop `Upgrade.rename_call/3` and use " <>
           "`Igniter.Code.Module.rename_function`"

  @tag subject: "Lagrange.Product.Upgrade.rename_call/4/igniter-renames-nothing-after-include-all"
  test "Igniter's rename_function renames no call after an include-all" do
    content =
      [files: %{"lib/test/request.ex" => @caller}]
      |> test_project()
      |> Igniter.include_all_elixir_files()
      |> Igniter.Refactors.Rename.rename_function(
        {Lagrange.Engine, :signal},
        {Lagrange.Engine.Port.AgentRuns, :signal},
        arity: 4
      )
      |> Map.fetch!(:rewrite)
      |> Rewrite.source!("lib/test/request.ex")
      |> Rewrite.Source.get(:content)

    assert content =~ "Engine.signal(run_id, :go", @fixed
    assert content =~ "Lagrange.Engine.signal(run_id, :ask", @fixed
    refute content =~ "AgentRuns.signal(", @fixed
  end
end
