defmodule LagrangeWeb.Shell.UI.GuidePanelTest do
  @moduledoc """
  What `LagrangeWeb.Shell.UI.GuidePanel` states before any script: a
  non-modal dialog in the top layer, named by its title.
  """
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.UI.GuidePanel

  defp panel(assigns \\ %{}) do
    assigns = Map.merge(%{by: "self", muted: false}, assigns)

    ~H"""
    <GuidePanel.guide_panel
      id="tour"
      kind="build"
      title="Ready to build"
      placement="low"
      opened-by={@by}
      guide-key="k1"
      region="canvas"
      muted={@muted}
      on-close="closed"
      on-mute="ticked"
    >
      The design is complete.
      <:actions><button type="button">Build the app</button></:actions>
    </GuidePanel.guide_panel>
    """
    |> rendered_to_string()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(~s|[data-component="guide-panel"]|)
  end

  defp attribute(node, name), do: node |> LazyHTML.attribute(name) |> List.first()

  @tag subject: "LagrangeWeb.Shell.UI.GuidePanel/manual-popover-dialog-not-modal"
  test "it is a manual popover and a dialog that is not modal" do
    panel = panel()

    assert attribute(panel, "popover") == "manual"
    assert attribute(panel, "role") == "dialog"
    assert attribute(panel, "aria-modal") == nil
  end

  @tag subject: "LagrangeWeb.Shell.UI.GuidePanel/named-title"
  test "it is named by its title" do
    panel = panel()
    title = LazyHTML.query(panel, "#" <> attribute(panel, "aria-labelledby"))

    assert String.trim(LazyHTML.text(title)) == "Ready to build"
  end

  @tag subject: "LagrangeWeb.Shell.UI.GuidePanel/close-control-name-fires-what"
  test "its close control has a name and fires what it was given" do
    close = LazyHTML.query(panel(), ~s|button[data-part="guide-close"]|)

    assert attribute(close, "aria-label") == "Close"
    assert attribute(close, "phx-click") == "closed"
  end

  @tag subject: "LagrangeWeb.Shell.UI.GuidePanel/says-what-about-where-sits"
  test "it says what it is about, where it sits and who opened it" do
    panel = panel(%{by: "press"})

    assert attribute(panel, "data-kind") == "build"
    assert attribute(panel, "data-placement") == "low"
    assert attribute(panel, "data-opened-by") == "press"
    assert attribute(panel, "data-guide-key") == "k1"
    assert attribute(panel, "data-region") == "canvas"
  end

  @tag subject: "LagrangeWeb.Shell.UI.GuidePanel/tick-shows-what-server-holds"
  test "the tick shows what the server holds" do
    tick = ~s|input[type="checkbox"][data-part="guide-mute"]|

    assert panel() |> LazyHTML.query(tick <> "[checked]") |> Enum.count() == 0
    assert panel(%{muted: true}) |> LazyHTML.query(tick <> "[checked]") |> Enum.count() == 1
    assert panel() |> LazyHTML.query(tick) |> attribute("phx-click") == "ticked"
  end

  defp footer(assigns) do
    ~H"""
    <GuidePanel.guide_panel
      id="tour"
      kind="build"
      title="Ready to build"
      mutable={@mutable}
      on-mute="ticked"
    >
      The design is complete.
      <:actions><button type="button">Build the app</button></:actions>
      <:mute_note>Switch it back on in Settings.</:mute_note>
    </GuidePanel.guide_panel>
    """
    |> rendered_to_string()
  end

  defp position(html, needle) do
    {at, _length} = :binary.match(html, needle)
    at
  end

  @tag scenario: "web-shell/FR-440/S1"
  test "the actions come before the tick and the note follows it" do
    html = footer(%{mutable: true})

    actions = position(html, ~s|data-part="guide-actions"|)
    tick = position(html, ~s|data-part="guide-mute"|)
    note = position(html, ~s|data-part="guide-mute-note"|)

    assert actions < tick
    assert tick < note
    assert html =~ "Switch it back on in Settings."
  end

  @tag scenario: "web-shell/FR-440/S2"
  test "a panel that is not mutable offers no tick and no note" do
    html = footer(%{mutable: false})

    refute html =~ ~s|data-part="guide-mute"|
    refute html =~ ~s|data-part="guide-mute-note"|
    assert html =~ "Build the app"
  end
end
