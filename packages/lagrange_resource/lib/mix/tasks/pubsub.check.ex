defmodule Mix.Tasks.Pubsub.Check do
  use Boundary, classify_to: Lagrange.Resource
  @shortdoc "Reports a subscription to a resource's PubSub topic outside a live view"

  @moduledoc """
  Runs `Lagrange.Resource.PubSub.Check` over every `.ex` file in the `lib`
  directories the given globs name under the project root, `lib` by
  default (`platform/FR-120`). Fails on a finding the allowance
  `ops/baselines/pubsub_check.tsv` (`file<TAB>module<TAB>reason`) does not
  hold, and on an allowance line no finding matches, so the allowance only
  shrinks.

      mix pubsub.check [LIB_GLOB...]
  """
  use Mix.Task

  alias Lagrange.Resource.PubSub.Check

  @allowance "ops/baselines/pubsub_check.tsv"

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("loadconfig")
    root = root()
    globs = if argv == [], do: ["lib"], else: argv

    findings =
      globs
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "**/*.ex")))
      |> Enum.sort()
      |> Enum.map(&{Path.relative_to(&1, root), File.read!(&1)})
      |> Check.scan()

    case Check.check(findings, allowance(Path.join(root, @allowance))) do
      :ok ->
        Mix.shell().info("pubsub.check: #{length(findings)} allowed finding(s), none new")

      {:error, lines} ->
        Enum.each(lines, fn line -> Mix.shell().error(line) end)

        Mix.raise(
          "pubsub.check: #{length(lines)} finding(s). Fix: fold the topic in a live view, " <>
            "or deliver the reaction with AshOban.Signals; drop each stale line from #{@allowance}"
        )
    end
  end

  defp root do
    case Mix.Project.config()[:build_path] do
      nil -> File.cwd!()
      build -> build |> Path.expand() |> Path.dirname()
    end
  end

  defp allowance(path) do
    case File.read(path) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [file, module | _reason] = String.split(line, "\t"),
            into: MapSet.new(),
            do: {file, module}

      {:error, :enoent} ->
        MapSet.new()
    end
  end
end
