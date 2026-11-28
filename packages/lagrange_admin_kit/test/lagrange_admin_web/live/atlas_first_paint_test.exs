defmodule LagrangeAdminWeb.AtlasFirstPaintTest do
  @moduledoc "The atlas pages build the atlas once, on the connected socket."
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  @loading "Building the atlas…"

  defp role, do: hd(Lagrange.Engine.Profiles.Subjects.roles())

  @tag subject: "LagrangeAdminWeb.AtlasLive.Map/first-paint-builds-nothing"
  test "the map's first HTML waits for the atlas and the connected view shows it", %{conn: conn} do
    html = conn |> get("/agents/map") |> html_response(200)
    assert html =~ @loading
    refute html =~ "flowchart"

    {:ok, view, _html} = live(conn, "/agents/map")
    render_async(view)
    assert has_element?(view, "#atlas-nodes [data-node]")
    refute render(view) =~ @loading
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Flow/first-paint-builds-nothing"
  test "the flow's first HTML waits for the atlas and the connected view shows it", %{conn: conn} do
    assert conn |> get("/agents/flow") |> html_response(200) =~ @loading

    {:ok, view, _html} = live(conn, "/agents/flow")
    render_async(view)
    assert has_element?(view, "#flow-rows")
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Inspector/first-paint-builds-nothing"
  test "the inspector's first HTML waits for the atlas and the connected view shows it", %{
    conn: conn
  } do
    assert conn |> get("/agents/map/#{role()}") |> html_response(200) =~ @loading

    {:ok, view, _html} = live(conn, "/agents/map/#{role()}")
    render_async(view)
    assert has_element?(view, "#inspector-passes")
  end

  @tag subject: "LagrangeAdminWeb.AtlasLive.Map/a-patch-rebuilds"
  test "a plan change on the connected map rebuilds the atlas", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/agents/map")
    render_async(view)

    view |> element("#plan-selector") |> render_change(%{"plan" => "free"})
    assert_patch(view)
    render_async(view)
    assert has_element?(view, "#atlas-nodes [data-node]")
  end

  @tag subject: "LagrangeAdminWeb.AgentProfileLive/first-paint-builds-nothing"
  test "an agent profile's first HTML waits for the atlas and the connected view shows it", %{
    conn: conn
  } do
    html = conn |> get("/agents/profiles/#{role()}") |> html_response(200)
    assert html =~ @loading
    refute html =~ "Stage "

    {:ok, view, _html} = live(conn, "/agents/profiles/#{role()}")
    render_async(view)
    assert view |> element("[data-overview=passes]") |> render() =~ "Stage "
  end
end
