defmodule Gatehouse.Review.Affected do
  @moduledoc """
  The affected-tests source of `mix gatehouse.review` (`verification/FR-906`):
  each test file whose closure holds a file the diff changes, as
  `mix gatehouse.affected --since BASE` selects them.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Review.Source

  alias Gatehouse.Review.{Diff, Finding}
  alias Gatehouse.Tests.{Affected, Store}

  @impl true
  def name, do: :affected

  @impl true
  def run(%Diff{root: root, base: base}, _opts) do
    graph = Affected.graph(root, Store.default(root))

    if graph.tests == [] do
      {:not_run, "no test files under `tests: [tests:]` of .gatehouse.exs"}
    else
      {:ok,
       for {test, cause} <- Affected.since(graph, base) do
         Finding.new!(
           source: :affected,
           rule: "affected",
           file: test,
           line: 1,
           claim: "loads #{cause}, which this diff changes.",
           failure: "this test can fail on the change and has to pass before a push.",
           fix: "mix gatehouse.affected --since #{base}"
         )
       end}
    end
  end
end
