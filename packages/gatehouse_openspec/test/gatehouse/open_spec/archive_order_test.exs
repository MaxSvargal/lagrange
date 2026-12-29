defmodule Gatehouse.OpenSpec.ArchiveOrderTest do
  # protects: verification/FR-10637 what orders two archives of one batch
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.ArchiveOrder

  defp block(title, text \\ "It SHALL hold."),
    do: "### Requirement: #{title}\n\n#{text}\n\n"

  defp delta(verb, title, text \\ "It SHALL hold."),
    do: "## #{verb} Requirements\n\n" <> block(title, text)

  defp renamed(from, to) do
    "## RENAMED Requirements\n\n- FROM: `### Requirement: #{from}`\n- TO: `### Requirement: #{to}`\n\n"
  end

  defp order(changes, final) do
    changes = for {name, delta} <- changes, do: {name, %{"orders" => delta}}
    ArchiveOrder.of(changes, fn "orders" -> "# orders\n\n## Requirements\n\n" <> final end)
  end

  @tag scenario: "verification/FR-10637/S1"
  test "each of these pairs is archived in the order that gives the final spec" do
    for {why, a, z, final} <- [
          {"modified after it was added", delta("MODIFIED", "x"), delta("ADDED", "x"), ""},
          {"removed after it was added", delta("REMOVED", "x"), delta("ADDED", "x"), ""},
          {"removed after it was modified", delta("REMOVED", "x"), delta("MODIFIED", "x"), ""},
          {"renamed after it was modified", renamed("x", "y"), delta("MODIFIED", "x"), ""},
          {"modified after it was renamed", delta("MODIFIED", "y"), renamed("x", "y"), ""},
          {"the text that stayed is the last", delta("MODIFIED", "x", "New."),
           delta("MODIFIED", "x", "Old."), block("x", "New.")},
          {"appended in this order", delta("ADDED", "y"), delta("ADDED", "x"),
           block("x") <> block("y")}
        ] do
      assert order([{"a", a}, {"z", z}], final) == ["z", "a"], why
    end
  end

  @tag subject: "verification/FR-10637/nothing-orders-them"
  test "changes nothing orders keep their place, and a cycle ends" do
    assert ArchiveOrder.of([{"b", %{}}, {"a", %{"orders" => ""}}], fn _ -> "" end) == ["b", "a"]

    cycle = [{"a", renamed("x", "y")}, {"b", renamed("y", "x") <> delta("ADDED", "x")}]
    assert Enum.sort(order(cycle, block("x"))) == ["a", "b"]
  end
end
