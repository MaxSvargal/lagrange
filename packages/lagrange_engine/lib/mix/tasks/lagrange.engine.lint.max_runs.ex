defmodule Mix.Tasks.Lagrange.Engine.Lint.MaxRuns do
  use Boundary, classify_to: Lagrange.Engine
  @shortdoc "Counts the max_runs: literals with no reason comment, failing over a ceiling"

  @moduledoc """
  Counts the `max_runs:` literals in each app's `test/**/*.exs` that carry
  no comment on their line or the line above (`verification/FR-019`,
  `verification/FR-1075`). A property with no literal runs at the profile's
  count, `config :stream_data, max_runs:`. Runs with `MIX_ENV=test`.

      mix lagrange.engine.lint.max_runs [--ceiling <file>]

  With `--ceiling` a count over the number the file holds fails, naming
  each literal; with none the count is printed and passes.
  """
  use Mix.Task

  @compile {:no_warn_undefined, Lagrange.Examples.RunsLint}

  @impl Mix.Task
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: [ceiling: :string])

    unless Code.ensure_loaded?(Lagrange.Examples.RunsLint),
      do: Mix.raise("lagrange.engine.lint.max_runs runs with MIX_ENV=test")

    apps = Mix.Project.apps_paths() || %{Mix.Project.config()[:app] => "."}
    globs = for {_app, path} <- Enum.sort(apps), do: under(path, "test/**/*.exs")
    findings = Lagrange.Examples.RunsLint.findings(".", globs)
    count = length(findings)

    case ceiling(opts[:ceiling]) do
      ceiling when is_integer(ceiling) and count > ceiling ->
        Mix.raise(
          "lint.max_runs: #{count} bare max_runs: literals exceed the ceiling #{ceiling} in " <>
            "#{opts[:ceiling]}\nFix: at each file:line below, drop the literal to run at the " <>
            "profile, or state its reason in a comment:\n" <>
            Enum.map_join(findings, "\n", fn {path, line} -> "  #{path}:#{line}" end)
        )

      ceiling ->
        Mix.shell().info(
          "lint.max_runs: #{count}#{if ceiling, do: "/#{ceiling}"} bare max_runs: literals"
        )
    end
  end

  defp under(".", glob), do: glob
  defp under(path, glob), do: Path.join(path, glob)

  defp ceiling(nil), do: nil

  defp ceiling(path) do
    case File.read(path) do
      {:ok, text} -> text |> String.trim() |> String.to_integer()
      {:error, reason} -> Mix.raise("lint.max_runs: cannot read the ceiling #{path}: #{reason}")
    end
  end
end
