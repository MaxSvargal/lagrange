defmodule Gatehouse.OpenSpec.Consumers do
  @moduledoc """
  A draft declares its `level:`, and a draft at `level: platform` names its
  consumers in a `## Consumers` section of its `proposal.md`
  (`verification/FR-058`). A first consumer's path is looked up under the
  project root and each `openspec: [consumer_roots:]` directory; while a
  consumer root is not on disk, a path found nowhere is reported as
  unchecked rather than failed.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{Metadata, Tree}

  @levels ~w(platform product structure process)
  @incubating "one (incubating)"
  @package_lib ~r{packages/[A-Za-z0-9_.-]+/lib\b}

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    tree = Tree.load(root, settings)
    roots = Enum.map(settings[:consumer_roots], &Path.expand(&1, root))

    for change <- tree.changes,
        Metadata.text(change.metadata, "status") == "draft",
        finding <- judge(change, root, roots),
        do: finding
  end

  defp judge(change, root, roots) do
    case Metadata.text(change.metadata, "level") do
      nil -> [fail(change, "no `level:` in .openspec.yaml (one of #{levels()})")]
      "platform" -> consumers(change, root, roots)
      level when level in @levels -> []
      level -> [fail(change, "`level: #{level}` is not one of #{levels()}")]
    end
  end

  defp consumers(change, root, roots) do
    proposal =
      case File.read(Path.join([root, change.dir, "proposal.md"])) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    case section(proposal) do
      nil ->
        [fail(change, "`level: platform` and proposal.md has no `## Consumers` section")]

      body ->
        if String.contains?(body, @incubating),
          do: incubating(change, proposal),
          else: named(change, body, root, roots)
    end
  end

  defp incubating(change, proposal) do
    case Regex.run(@package_lib, proposal <> "\n" <> (change.tasks || "")) do
      nil -> []
      [path] -> [fail(change, "`#{@incubating}` but its proposal or tasks.md names `#{path}`")]
    end
  end

  defp named(change, body, root, roots) do
    consumers = items(body)

    cond do
      length(consumers) < 2 ->
        [
          fail(
            change,
            "the Consumers section names #{length(consumers)} consumer(s); it needs two, or `#{@incubating}`"
          )
        ]

      not Regex.match?(~r/^\W*Cost:/m, body) ->
        [fail(change, "the Consumers section has no `Cost:` line")]

      not Regex.match?(~r/^\W*Escape hatch:/m, body) ->
        [fail(change, "the Consumers section has no `Escape hatch:` line")]

      true ->
        first(change, hd(consumers), root, roots)
    end
  end

  defp first(change, consumer, root, roots) do
    paths = paths(consumer)
    missing = Enum.reject(roots, &File.dir?/1)

    cond do
      Enum.any?(
        for(dir <- [root | roots], path <- paths, do: Path.join(dir, path)),
        &File.exists?/1
      ) ->
        []

      paths != [] and missing != [] ->
        [
          %Finding{
            rule: "consumers",
            file: Path.join(change.dir, "proposal.md"),
            advisory: true,
            message:
              "unchecked: the first consumer's #{Enum.map_join(paths, ", ", &"`#{&1}`")} is not in this checkout, and the consumer root(s) #{Enum.map_join(missing, ", ", &Path.relative_to(&1, root))} are not on disk"
          }
        ]

      true ->
        [fail(change, "the first consumer names no path that exists: #{String.trim(consumer)}")]
    end
  end

  defp fail(change, message),
    do: %Finding{
      rule: "consumers",
      file: Path.join(change.dir, "proposal.md"),
      message: "#{change.id}: #{message}"
    }

  defp levels, do: Enum.join(@levels, ", ")

  defp section(proposal) do
    case Regex.run(~r/^## Consumers[ \t]*\n(.*?)(?=^## |\z)/ms, proposal) do
      [_, body] -> body
      nil -> nil
    end
  end

  defp items(body) do
    for line <- String.split(body, "\n"),
        [text] <- [Regex.run(~r/^\s*(?:[-*]|\d+\.)\s+(.+)$/, line, capture: :all_but_first)],
        not Regex.match?(~r/^\W*(?:Cost|Escape hatch):/, text),
        do: text
  end

  defp paths(item) do
    ~r/`([^`\s]+)`/
    |> Regex.scan(item, capture: :all_but_first)
    |> List.flatten()
    |> Enum.map(&String.replace(&1, ~r/:\d+\z/, ""))
  end
end
