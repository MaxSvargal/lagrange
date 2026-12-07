defmodule Gatehouse.OpenSpec.Consumers do
  @moduledoc """
  A draft declares its `level:`, and a draft at `level: platform` names its
  consumers in a `## Consumers` section of its `proposal.md`
  (`verification/FR-058`): two, or one and a `Generic:` line that names a
  different product's use. A first consumer's path is looked up under the
  project root and each `openspec: [consumer_roots:]` directory. A relative
  root resolves against the main checkout of the repository, so a linked
  worktree, wherever it sits, looks in the same place the main checkout
  does. While a consumer root is not on disk, a path found nowhere is
  reported as `not checked: <root>`, neither passed nor failed.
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
    base = main_checkout(root)
    roots = Map.new(settings[:consumer_roots], &{&1, Path.expand(&1, base)})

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
      consumers == [] or (length(consumers) < 2 and not generic?(body)) ->
        [
          fail(
            change,
            "the Consumers section names #{length(consumers)} consumer(s); it needs two, one and a `Generic:` line, or `#{@incubating}`"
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
    missing = for {entry, dir} <- Enum.sort(roots), not File.dir?(dir), do: entry

    cond do
      Enum.any?(
        for(dir <- [root | Map.values(roots)], path <- paths, do: Path.join(dir, path)),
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
              "#{change.id}: not checked: #{Enum.join(missing, ", ")}; the first consumer's #{Enum.map_join(paths, ", ", &"`#{&1}`")} is in no consumer root on disk"
          }
        ]

      true ->
        [fail(change, "the first consumer names no path that exists: #{String.trim(consumer)}")]
    end
  end

  # ⚠️ The main checkout's directory when `root` is a linked worktree's top, so a lane
  # resolves `../sibling` where the main checkout does.
  defp main_checkout(root) do
    with {:ok, "gitdir: " <> gitdir} <- File.read(Path.join(root, ".git")),
         gitdir = gitdir |> String.trim() |> Path.expand(root),
         {:ok, common} <- File.read(Path.join(gitdir, "commondir")) do
      common |> String.trim() |> Path.expand(gitdir) |> Path.dirname()
    else
      _ -> root
    end
  end

  defp fail(change, message),
    do: %Finding{
      rule: "consumers",
      file: Path.join(change.dir, "proposal.md"),
      message: "#{change.id}: #{message}"
    }

  defp generic?(body), do: Regex.match?(~r/^\W*Generic:[ \t]*\S/m, body)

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
        not Regex.match?(~r/^\W*(?:Cost|Escape hatch|Generic):/, text),
        do: text
  end

  defp paths(item) do
    ~r/`([^`\s]+)`/
    |> Regex.scan(item, capture: :all_but_first)
    |> List.flatten()
    |> Enum.map(&String.replace(&1, ~r/:\d+\z/, ""))
  end
end
