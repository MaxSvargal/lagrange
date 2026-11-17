defmodule Mix.Tasks.AgentCursorsUpgradeTest do
  @moduledoc """
  The web kit's upgrader names each product call of the web kit's removed
  `LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1` (`platform/FR-101`).
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # protects: platform/FR-101 -- a product learns each place it still renders the removed cursors

  import Igniter.Test, only: [test_project: 1]

  @canvas """
  defmodule TestWeb.Canvas do
    def cursors(assigns), do: LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors(assigns)
  end
  """

  @tag subject: "Mix.Tasks.LagrangeWebKit.Upgrade/names-removed-agent-cursors"
  test "a call of the removed agent_cursors/1 gets a notice and no rewrite" do
    igniter =
      [files: %{"lib/test_web/canvas.ex" => @canvas}]
      |> test_project()
      |> Igniter.compose_task("lagrange_web_kit.upgrade", ["old", "new"])

    assert [notice] = Enum.filter(igniter.notices, &(&1 =~ "agent_cursors/1"))
    assert notice =~ "lib/test_web/canvas.ex:2"
    assert notice =~ "copy the component into the product"

    assert igniter.rewrite
           |> Rewrite.source!("lib/test_web/canvas.ex")
           |> Rewrite.Source.get(:content) == @canvas
  end
end
