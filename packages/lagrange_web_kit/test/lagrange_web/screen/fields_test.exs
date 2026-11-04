defmodule LagrangeWeb.Screen.FieldsTest do
  @moduledoc "A screen's columns and fields, drawn by attribute type (`web-shell/FR-413`)."
  use Lagrange.Platform.DataCase, async: true

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import LagrangeWeb.Test.ScreenCase

  @endpoint LagrangeWeb.Test.ScreenEndpoint

  setup do
    %{owner: person()}
  end

  @tag scenario: "web-shell/FR-413/S1"
  test "a reference column shows the unit's title as a link to the unit's card",
       %{owner: owner} do
    kilogram = unit("Kilogram")
    item = item(owner, %{unit_id: kilogram.id, price: Decimal.new("1234.5")})

    {:ok, _view, html} = live(signed_in(owner), "/catalog/items")
    doc = LazyHTML.from_document(html)

    link = LazyHTML.query(doc, ~s|a[href="/catalog/units/#{kilogram.id}/show"]|)
    assert link |> LazyHTML.text() |> String.trim() == "Kilogram"
    refute html =~ kilogram.id |> String.slice(0, 8) |> then(&">#{&1}")
    assert html =~ "1,234.5"

    assert doc |> LazyHTML.query("#item-action-edit-#{item.id}") |> Enum.any?(),
           "the owner, whose policy allows editing, sees the edit control"
  end

  @tag scenario: "web-shell/FR-413/S2"
  test "the unit picker offers only the units the actor may read", %{owner: owner} do
    unit("Kilogram")
    unit("Secret unit", true)

    {:ok, _view, html} = live(signed_in(owner), "/catalog/items/new")
    options = html |> LazyHTML.from_document() |> LazyHTML.query("select option")
    offered = Enum.map(options, &(&1 |> LazyHTML.text() |> String.trim()))

    assert "Kilogram" in offered
    refute "Secret unit" in offered
  end
end
