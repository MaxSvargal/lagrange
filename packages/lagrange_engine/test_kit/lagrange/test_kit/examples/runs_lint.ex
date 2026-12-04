if Mix.env() == :test do
  defmodule Lagrange.Examples.RunsLint do
    @moduledoc """
    A property's run count comes from the profile; a `max_runs:` literal
    states its reason in a comment on its line or the line above, and the
    bare ones stay at or under the ceiling (`verification/FR-019`).
    """
    use Boundary, top_level?: true
    @moduledoc tier: :internal

    @literal ~r/\bmax_runs:\s*\d/
    @comment ~r/(^|\s)#(\s|$)/

    @doc "The lines of `source` setting `max_runs:` to a literal with no comment on them or above."
    @spec bare(String.t()) :: [pos_integer()]
    def bare(source) do
      lines = String.split(source, "\n")

      for {line, number} <- Enum.with_index(lines, 1),
          Regex.match?(@literal, line),
          not Regex.match?(@comment, line),
          not (number > 1 and Regex.match?(@comment, Enum.at(lines, number - 2))),
          do: number
    end

    @doc "Each `{path, line}` of a bare `max_runs:` in the test sources `patterns` glob under `root`."
    @spec findings(String.t(), [String.t()]) :: [{String.t(), pos_integer()}]
    def findings(root, patterns \\ ["test/**/*.exs"]) do
      for pattern <- patterns,
          path <- root |> Path.join(pattern) |> Path.wildcard() |> Enum.sort(),
          line <- path |> File.read!() |> bare(),
          do: {Path.relative_to(path, root), line}
    end
  end
end
