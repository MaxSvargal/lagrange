defmodule LiveOptimisticTest do
  use ExUnit.Case, async: true

  alias Phoenix.LiveView.JS

  defp attrs(list), do: list |> Enum.reject(fn {_, value} -> is_nil(value) end) |> Map.new()

  test "a pick stays a native control and names its value" do
    assert %{
             "phx-click": "select",
             "phx-hook": "LiveOptimistic",
             "data-optimistic-group": "rows",
             "data-optimistic-event": "select",
             "data-optimistic-value": "a",
             "data-optimistic-attribute": "data-selected"
           } = attrs(LiveOptimistic.pick("select", "rows", "a"))
  end

  test "current replaces the default attribute" do
    drawn = attrs(LiveOptimistic.pick("select", "rows", "a", current: true))

    assert drawn[:"data-optimistic-current"] == true
    refute Map.has_key?(drawn, :"data-optimistic-attribute")
  end

  test "a custom press event writes no native binding" do
    drawn = attrs(LiveOptimistic.pick("expand", "dirs", "lib", on: "tree:open"))

    assert drawn[:"data-optimistic-on"] == "tree:open"
    refute Map.has_key?(drawn, :"phx-click")
  end

  test "a flip draws checked and carries its state key" do
    assert %{
             "phx-click": "toggle",
             "data-optimistic-attribute": "checked",
             "data-optimistic-state-key": "enabled"
           } = attrs(LiveOptimistic.flip("toggle", "switch", state_key: "enabled"))
  end

  test "a removal draws data-removed" do
    assert %{"data-optimistic-attribute": "data-removed", "data-optimistic-value": "removed"} =
             attrs(LiveOptimistic.remove("archive", "row-1"))
  end

  test "a submit binds natively and presses an input" do
    assert %{
             "phx-submit": "rename",
             "data-optimistic-on": "submit",
             "data-optimistic-input": "conversation[title]"
           } = attrs(LiveOptimistic.submit("rename", "title", "conversation[title]"))
  end

  test "a shown member presses nothing" do
    drawn = attrs(LiveOptimistic.shows("title", text: true))

    assert drawn[:"data-optimistic-text"] == true
    refute Map.has_key?(drawn, :"data-optimistic-event")
  end

  test "commands pass through for the hook to run" do
    exec = JS.dispatch("close")
    refused = JS.dispatch("open")

    assert %{"data-optimistic-exec": ^exec, "data-optimistic-refused": ^refused} =
             attrs(LiveOptimistic.pick("select", "rows", "a", exec: exec, refused: refused))
  end

  @tag scenario: "web-shell/FR-1959/S3"
  test "a declining control says so to the hook" do
    assert %{"data-optimistic-offline": "decline"} =
             attrs(LiveOptimistic.flip("toggle", "switch", offline: "decline"))

    refute Map.has_key?(
             attrs(LiveOptimistic.flip("toggle", "switch")),
             :"data-optimistic-offline"
           )
  end

  test "an unknown option raises" do
    assert_raise ArgumentError, fn ->
      LiveOptimistic.pick("select", "rows", "a", atribute: "x")
    end
  end
end
