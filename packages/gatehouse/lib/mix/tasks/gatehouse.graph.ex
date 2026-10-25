defmodule Mix.Tasks.Gatehouse.Graph do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Checks the edges of the graph: sources against layers, contexts and baseline"
  @moduledoc """
  Prints each finding of `Gatehouse.Graph.violations/2` over the edges of
  the `graph: [sources:]` in `.gatehouse.exs`.

      mix gatehouse.graph           # prints the findings
      mix gatehouse.graph --check   # also fails on any finding
  """
  use Mix.Task

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("compile")
    root = Gatehouse.Config.root()
    config = Gatehouse.Graph.config(root)
    findings = Gatehouse.Graph.violations(Gatehouse.Graph.edges(root, config), config)

    Enum.each(findings, &Mix.shell().info(Gatehouse.Finding.describe(&1)))

    if "--check" in args and findings != [],
      do: Mix.raise("#{length(findings)} graph finding(s)")
  end
end
