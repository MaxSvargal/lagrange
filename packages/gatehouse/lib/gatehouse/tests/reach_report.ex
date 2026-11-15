defmodule Gatehouse.Tests.ReachReport do
  @moduledoc """
  What `mix gatehouse.reach` prints (`testing/FR-1296`): the pairs a node
  closure adds to the module closure, and the spread of the own reach and of
  the full closure over the test files not tagged `closure: :tree`.
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Reach

  @doc """
  Each `{test, file}` whose file is in the node closure of `nodes` and not
  in the module closure of `modules`.
  """
  def compare(%Closure.Graph{mode: :node} = nodes, %Closure.Graph{mode: :module} = modules) do
    nodes
    |> measured()
    |> Task.async_stream(
      fn test ->
        nodes
        |> Closure.closure_in(test)
        |> MapSet.difference(Closure.closure_in(modules, test))
        |> Enum.sort()
        |> Enum.map(&{test, &1})
      end,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, pairs} -> pairs end)
  end

  # The own reach of `test`: the files reached from the test file alone.
  defp own(%Closure.Graph{mode: :node, reach: reach}, test),
    do: reach |> Reach.reach([{:source, test}]) |> Reach.files()

  @doc """
  The p10, p50, p90 and max file counts of the own reach and of the full
  closure with and without the globals, one line each.
  """
  def stats(%Closure.Graph{mode: :node} = graph) do
    tests = measured(graph)
    globals = MapSet.new(graph.globals)
    full = Map.new(tests, &{&1, Closure.closure_in(graph, &1)})

    [
      {"own reach", Enum.map(tests, &MapSet.size(own(graph, &1)))},
      {"full closure", Enum.map(tests, &MapSet.size(full[&1]))},
      {"full closure without the globals",
       Enum.map(tests, &MapSet.size(MapSet.difference(full[&1], globals)))}
    ]
    |> Enum.map(fn {label, counts} -> line(label, Enum.sort(counts)) end)
  end

  defp measured(graph), do: graph.tests -- graph.tree

  defp line(label, []), do: "#{label}: no test files"

  defp line(label, sorted) do
    [p10, p50, p90] = Enum.map([0.1, 0.5, 0.9], &rank(sorted, &1))

    "#{label}: p10 #{p10}, p50 #{p50}, p90 #{p90}, max #{List.last(sorted)} files " <>
      "over #{length(sorted)} test files"
  end

  defp rank(sorted, p), do: Enum.at(sorted, max(ceil(p * length(sorted)) - 1, 0))
end
