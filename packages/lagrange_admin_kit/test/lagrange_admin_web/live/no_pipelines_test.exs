defmodule LagrangeAdminWeb.NoPipelinesTest do
  @moduledoc "The agent pages of a host that registers no pipeline render empty (`engine/FR-475`)."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.delete(Lagrange.Engine.Config.all(), :pipelines)
    })

    :ok
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Shared/no-pipeline-registered-renders-empty"
  test "the agent and run pages render with no pipeline registered", %{conn: conn} do
    for path <- ~w(/agents /agents/prompts /agents/flow /agents/map/coder /runs) do
      assert {:ok, _view, _html} = live(conn, path), path
    end

    {:ok, view, _html} = live(conn, "/agents/map")
    assert has_element?(view, "#atlas-map")
    refute has_element?(view, "#atlas-nodes [data-node]")
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Server/no-pipeline-registered-renders-live-work"
  test "the live work page reads and renders this node with no pipeline registered", %{conn: conn} do
    start_supervised!({LagrangeAdminWeb.AtlasLive.Feed, ttl_ms: 0})

    {:ok, view, _html} = live(conn, "/agents/live")
    render_async(view)

    assert has_element?(view, "#live-queues")
    refute has_element?(view, "#live-error")
  end
end
