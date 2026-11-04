defmodule LagrangeWeb.Screen.OwnLiveViewTest do
  @moduledoc "A screen leaves the template in two steps and keeps its entry (`web-shell/FR-416`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeWeb.Test.ScreenCase

  alias LagrangeWeb.Shell.UI.SideNav
  alias LagrangeWeb.Test.ScreenRouter

  @endpoint LagrangeWeb.Test.ScreenEndpoint

  @tag scenario: "web-shell/FR-416/S1"
  test "a screen with its own LiveView draws it at its path and keeps its navigation entry" do
    {:ok, _view, html} = live(signed_in(person()), "/storage/shelves")
    assert html =~ "Shelves, drawn by their own page"

    nav =
      render_component(&SideNav.screen_nav/1, screens: ScreenRouter.__screens__())
      |> LazyHTML.from_fragment()

    entry = LazyHTML.query(nav, ~s|#screens-storage a[href="/storage/shelves"]|)
    assert entry |> LazyHTML.text() |> String.trim() == "Shelves"
  end

  test "a field's own Backpex module replaces the default drawing" do
    owner = person()
    item(owner, %{price: Decimal.new("1234.5")})

    {:ok, _view, html} = live(signed_in(owner), "/catalog/prices")
    tags = html |> LazyHTML.from_document() |> LazyHTML.query(".price-tag")

    assert tags |> LazyHTML.text() |> String.trim() == "1234.5"
    refute html =~ "1,234.5"
  end
end
