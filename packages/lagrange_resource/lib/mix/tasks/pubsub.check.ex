defmodule Mix.Tasks.Pubsub.Check do
  use Boundary, classify_to: Lagrange.Resource
  @shortdoc "Reports a subscription to a resource's PubSub topic outside a live view"

  @moduledoc """
  Runs `Lagrange.Resource.PubSub.Check` over every `.ex` file in the `lib`
  directories the given globs name under the project root, `lib` by
  default (`platform/FR-120`). Fails on a finding the allowance
  `ops/baselines/pubsub_check.tsv` (`file<TAB>module<TAB>reason`) does not
  hold, and on an allowance line no finding matches, so the allowance only
  shrinks. It also reports a topic that names no tenant, a publication or a
  `topic` function, outside `ops/baselines/pubsub_topics.tsv`, which shrinks
  the same way (`platform/FR-340`).

      mix pubsub.check [LIB_GLOB...]
  """
  use Mix.Task

  alias Lagrange.Resource.PubSub.Check

  @allowance "ops/baselines/pubsub_check.tsv"
  @topics_allowance "ops/baselines/pubsub_topics.tsv"

  @impl Mix.Task
  def run(argv) do
    Mix.Task.run("loadconfig")
    root = root()
    globs = if argv == [], do: ["lib"], else: argv

    sources =
      globs
      |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "**/*.ex")))
      |> Enum.sort()
      |> Enum.map(&{Path.relative_to(&1, root), File.read!(&1)})

    findings = Check.scan(sources)
    topics = Check.scan_topics(sources)

    results = [
      {Check.check(findings, allowance(Path.join(root, @allowance))),
       "Fix: fold the topic in a live view, or deliver the reaction with AshOban.Signals; " <>
         "drop each stale line from #{@allowance}"},
      {Check.check_topics(topics, allowance(Path.join(root, @topics_allowance))),
       "Fix: name the tenant in the topic, or give the topic a reason in #{@topics_allowance}; " <>
         "drop each stale line from it"}
    ]

    case for({{:error, lines}, fix} <- results, do: {lines, fix}) do
      [] ->
        Mix.shell().info(
          "pubsub.check: #{length(findings)} allowed finding(s), #{length(topics)} allowed topic(s), none new"
        )

      failed ->
        Enum.each(failed, fn {lines, _fix} ->
          Enum.each(lines, fn line -> Mix.shell().error(line) end)
        end)

        Mix.raise(
          "pubsub.check: #{failed |> Enum.map(&length(elem(&1, 0))) |> Enum.sum()} finding(s). " <>
            Enum.map_join(failed, " ", &elem(&1, 1))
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
