defmodule Gatehouse.Tests.MarksTest do
  # protects: testing/FR-12279, a start that loses a node leaves a test unselected
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Bitwise

  alias Gatehouse.Tests.Marks

  defp graph do
    gen all(
          size <- integer(1..12),
          edges <- list_of({integer(1..size), integer(1..size)}, max_length: 30),
          starts <- list_of(list_of(integer(1..size), max_length: 3), max_length: 70)
        ) do
      {Enum.group_by(edges, &elem(&1, 0), &elem(&1, 1)), starts}
    end
  end

  # One walk for each start.
  defp reached(edges, nodes, seen \\ MapSet.new()) do
    Enum.reduce(nodes, seen, fn node, seen ->
      if node in seen,
        do: seen,
        else: reached(edges, Map.get(edges, node, []), MapSet.put(seen, node))
    end)
  end

  @tag scenario: "testing/FR-12279/S1"
  property "the marks of one walk are the nodes a walk for each start reaches" do
    check all({edges, starts} <- graph(), max_runs: 300) do
      marks = Marks.of(edges, starts)
      each = Enum.map(starts, &reached(edges, &1))

      for {nodes, i} <- Enum.with_index(each) do
        assert MapSet.new(for {node, mark} <- marks, (mark &&& 1 <<< i) != 0, do: node) == nodes
      end

      assert marks |> Map.keys() |> MapSet.new() ==
               Enum.reduce(each, MapSet.new(), &MapSet.union/2)

      marked = Enum.sort(marks)

      assert Marks.each(marked, length(starts), &{&1, &2}) ==
               for({nodes, i} <- Enum.with_index(each), do: {i, Enum.sort(nodes)})
    end
  end
end
