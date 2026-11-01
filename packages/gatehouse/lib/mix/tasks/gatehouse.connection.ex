defmodule Mix.Tasks.Gatehouse.Connection do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Holds the framework keys a product's config sets under a committed ceiling"
  @moduledoc """
  Counts the framework keys the product's config files set and fails when the
  count exceeds the ceiling file (`platform/FR-089`). A count below the ceiling
  passes and prints the lower number to commit. `Gatehouse.Connection` says
  what a framework key is.

      mix gatehouse.connection --ceiling connection.ceiling
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _} = OptionParser.parse!(argv, strict: [ceiling: :string])
    ceiling = opts[:ceiling] || Mix.raise("mix gatehouse.connection needs --ceiling <file>")

    case Gatehouse.Connection.verdict(Gatehouse.Config.root(), ceiling) do
      {:ok, report} ->
        IO.puts(report)

      {:error, report} ->
        IO.puts(report)
        exit({:shutdown, 1})
    end
  end
end
