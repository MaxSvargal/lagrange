defmodule Mix.Tasks.Lagrange.Examples.Matrix do
  use Boundary, classify_to: Lagrange.Resource
  @shortdoc "Runs the access matrix cells of the domain suites, or writes their decisions"

  @moduledoc """
  Runs the tests tagged `:matrix`, the access matrix cells of the domain
  suites with `matrix:` (`verification/FR-1234`), under `MIX_ENV=test`.

      mix lagrange.examples.matrix [--write [--change ID]] [TEST_ARGS...]

  Without `--write` the cells are checked against their matrix files. With
  `--write` each cell's decision is recorded instead and written into its
  file: new rows join, and a row that turns from refuse to allow is written
  only with `--change ID`, as its `# change:` tail; otherwise nothing is
  written and the task names each such row.
  """
  use Mix.Task

  @matrix Lagrange.Examples.Matrix

  @impl Mix.Task
  def run(argv) do
    if Mix.env() != :test,
      do: Mix.raise("run it as `MIX_ENV=test mix lagrange.examples.matrix`")

    {write?, change, test_args} = parse(argv, false, nil, [])

    if write? do
      Code.ensure_loaded!(@matrix)
      apply(@matrix, :record, [])
    end

    Mix.Task.run("test", ["--only", "matrix" | test_args])

    if write?, do: write(change)
  end

  defp write(change) do
    for {path, decisions} <- apply(@matrix, :recorded, []) do
      try do
        apply(@matrix, :write, [path, decisions, [change: change]])
      rescue
        error in ArgumentError -> Mix.raise(error.message)
      end

      Mix.shell().info("#{path}: #{map_size(decisions)} cells written")
    end
  end

  defp parse(["--write" | rest], _write?, change, args), do: parse(rest, true, change, args)
  defp parse(["--change", id | rest], write?, _change, args), do: parse(rest, write?, id, args)
  defp parse([arg | rest], write?, change, args), do: parse(rest, write?, change, [arg | args])
  defp parse([], write?, change, args), do: {write?, change, Enum.reverse(args)}
end
