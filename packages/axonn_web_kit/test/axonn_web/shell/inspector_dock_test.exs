defmodule AxonnWeb.Shell.InspectorDockTest do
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
    <AxonnWeb.Shell.Layout.layout arrangement={:project}>
      <:rail>
        <aside id="studio-sidebar" class="ax-rail-float"></aside>
      </:rail>
      <:card>card</:card>
      <:inspector :if={@inspector?}>
        <aside id="studio-panel"></aside>
      </:inspector>
    </AxonnWeb.Shell.Layout.layout>
    """
    |> rendered_to_string()
    |> LazyHTML.from_fragment()
  end

  defp attribute(doc, selector, name),
    do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name) |> List.first()

  @tag subject: "AxonnWeb.Shell.Layout/inspector-dock"
  test "the editor floats in a dock over the card, not beside it (studio/FR-530/S2, BUG-031)" do
    doc = render_layout(true)

    assert [_] =
             doc
             |> LazyHTML.query("#studio-arrangement ~ #studio-inspector-dock #studio-panel")
             |> Enum.to_list()

    assert attribute(doc, "#studio-inspector-dock", "class") =~ "ax-inspector-dock"
    assert attribute(doc, "#studio", "data-arrangement") == "project"

    assert render_layout(false) |> LazyHTML.query("#studio-inspector-dock") |> Enum.to_list() ==
             []
  end

  @tag subject: "AxonnWeb.Shell.Layout/inspector-collapses"
  test "a resize released below half the minimum collapses the dock to its toolbar (studio/FR-531/S1)" do
    doc = render_layout(true)

    assert attribute(doc, "#studio-inspector-resize", "data-collapse-target") ==
             "studio-inspector-dock"

    assert attribute(doc, "#studio-inspector-resize", "data-collapse-attribute") == "data-dock"
    assert attribute(doc, "#studio-inspector-resize", "data-collapse-value") == "collapsed"
    assert attribute(doc, "#studio-inspector-expand", "phx-click") =~ ~s(["open"])
  end
end
