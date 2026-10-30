defmodule LagrangeWeb.Shell.InspectorDockTest do
  @moduledoc """
  `studio/FR-530`, `studio/FR-531`: the canvas fills the surface and the
  editor floats over it in a dock that slides in and collapses to a toolbar.
  """
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  defp render_layout(inspector?) do
    assigns = %{inspector?: inspector?}

    ~H"""
    <LagrangeWeb.Shell.Layout.layout arrangement={:project}>
      <:rail>
        <aside id="studio-sidebar" class="ax-rail-float"></aside>
      </:rail>
      <:card>card</:card>
      <:inspector :if={@inspector?}>
        <aside id="studio-panel"></aside>
      </:inspector>
    </LagrangeWeb.Shell.Layout.layout>
    """
    |> rendered_to_string()
    |> LazyHTML.from_fragment()
  end

  defp attribute(doc, selector, name),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name) |> List.first()

  @tag subject: "LagrangeWeb.Shell.Layout/inspector-dock"
  test "the editor floats in a dock over the card, not beside it (studio/FR-530/S2, BUG-031)" do
    doc = render_layout(true)

    assert [_] =
             doc
             |> LazyHTML.query("#studio-arrangement ~ #studio-inspector-dock #studio-panel")
             |> Enum.to_list()

    assert attribute(doc, "#studio-inspector-dock", "class") =~ "ax-inspector-dock"
    assert attribute(doc, "#studio", "data-arrangement") == "project"

    assert attribute(doc, "#studio-inspector-dock", "data-filled") == "true"

    assert render_layout(false) |> attribute("#studio-inspector-dock", "data-filled") == "false"
  end

  @tag subject: "LagrangeWeb.Shell.Layout/inspector-collapses"
  test "a resize released below half the minimum collapses the dock to its toolbar (studio/FR-531/S1)" do
    doc = render_layout(true)

    assert attribute(doc, "#studio-inspector-resize", "data-collapse-target") ==
             "studio-inspector-dock"

    assert attribute(doc, "#studio-inspector-resize", "data-collapse-attribute") == "data-dock"
    assert attribute(doc, "#studio-inspector-resize", "data-collapse-value") == "collapsed"
    assert attribute(doc, "#studio-inspector-expand", "phx-click") =~ ~s(["open"])
  end

  @tag subject: "LagrangeWeb.Shell.Layout/inspector-empty"
  test "an empty dock draws no resize handle, with no panel to resize" do
    doc = render_layout(false)

    assert doc
           |> LazyHTML.query("#studio-inspector-resize, #studio-inspector-sheet-resize")
           |> Enum.to_list() == []
  end

  @tag subject: "LagrangeWeb.Shell.Layout/inspector-sheet"
  test "below the column tier the dock is a sheet with a grip that collapses it (studio/FR-537/S1, BUG-047)" do
    doc = render_layout(true)
    grip = "#studio-inspector-dock > #studio-inspector-sheet-resize"

    assert attribute(doc, grip, "class") =~ "ax-sheet-grip"
    assert attribute(doc, grip, "class") =~ "md:hidden"
    assert attribute(doc, grip, "data-edge") == "block-start"
    assert attribute(doc, grip, "data-property") == "--ax-dock-h"
    assert attribute(doc, grip, "data-target") == "studio-inspector-dock"
    assert attribute(doc, grip, "data-collapse-attribute") == "data-dock"
    assert attribute(doc, grip, "data-collapse-value") == "collapsed"
  end

  @tag subject: "LagrangeWeb.Shell.Layout/bottom-bar"
  test "the project arrangement has a menu bar that brings in the chat and the menu (studio/FR-532/S1, BUG-045)" do
    doc = render_layout(false)

    assert attribute(doc, "[data-part=bottom-bar]", "class") =~ "md:hidden"
    chat = attribute(doc, "[data-part=bottom-bar] #studio-rail-sheet-toggle", "phx-click")
    assert chat =~ "axonn:layer"
    assert chat =~ ~s("layer":"main")

    history = attribute(doc, "[data-part=bottom-bar] #studio-rail-history-toggle", "phx-click")
    assert history =~ ~s("layer":"menu")

    assert doc |> LazyHTML.query("#studio-inspector-sheet-toggle") |> Enum.to_list() == []
    assert doc |> LazyHTML.query("#studio-rail-overlay-trigger") |> Enum.to_list() == []
  end
end
