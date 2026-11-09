defmodule LagrangeWeb.Screen.RouterTest do
  @moduledoc "One router call mounts every screen and lists it in the navigation (`web-shell/FR-427`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeWeb.Test.ScreenCase

  alias LagrangeWeb.Shell.UI.SideNav

  @endpoint nil

  @tag scenario: "web-shell/FR-427/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a new screen module answers at its path and is listed under its area",
       %{tmp_dir: dir} do
    screen =
      Module.concat(LagrangeWeb.Test.Screens, "Shelves#{System.unique_integer([:positive])}")

    write_screen(dir, screen, key: :shelves, area: "Storage", path: "/storage/shelves")
    unit("Top shelf")

    router = compile_router(dir)
    {endpoint, _} = spec = endpoint(router)
    start_supervised!(spec)

    conn = dispatch(signed_in(person()), endpoint, :get, "/storage/shelves")
    {:ok, _view, html} = live(conn)
    assert html =~ "Top shelf"

    nav =
      render_component(&SideNav.screen_nav/1, screens: router.__screens__())
      |> LazyHTML.from_fragment()

    assert nav |> LazyHTML.query("#screens-storage-label") |> LazyHTML.text() =~ "Storage"

    entry = LazyHTML.query(nav, ~s|#screens-storage a[href="/storage/shelves"]|)
    assert entry |> LazyHTML.text() |> String.trim() == screen.plural_name()
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a screen file added after the router compiled makes the router stale",
       %{tmp_dir: dir} do
    n = System.unique_integer([:positive])

    write_screen(dir, Module.concat(LagrangeWeb.Test.Screens, "Racks#{n}"),
      key: :racks,
      area: "Storage",
      path: "/storage/racks"
    )

    router = compile_router(dir)
    refute router.__mix_recompile__?()

    write_screen(dir, Module.concat(LagrangeWeb.Test.Screens, "Bins#{n}"),
      key: :bins,
      area: "Storage",
      path: "/storage/bins"
    )

    assert router.__mix_recompile__?()
  end

  test "the navigation groups screens by area in the order the areas first appear" do
    screens = [
      %{area: "Catalog", path: "/catalog/items", title: "Items"},
      %{area: "Sales", path: "/sales/orders", title: "Orders"},
      %{area: "Catalog", path: "/catalog/units", title: "Units"}
    ]

    nav =
      render_component(&SideNav.screen_nav/1,
        screens: screens,
        current_path: "/catalog/units/1/show"
      )
      |> LazyHTML.from_fragment()

    groups =
      nav
      |> LazyHTML.query("li[data-part=side-nav-group]")
      |> Enum.map(&LazyHTML.attribute(&1, "id"))

    assert groups == [["screens-catalog"], ["screens-sales"]]

    catalog =
      nav |> LazyHTML.query("#screens-catalog a") |> Enum.map(&String.trim(LazyHTML.text(&1)))

    assert catalog == ["Items", "Units"]

    assert nav |> LazyHTML.query(~s|a[aria-current="page"]|) |> LazyHTML.text() =~ "Units"
  end
end
