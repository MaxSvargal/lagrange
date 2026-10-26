defmodule Gatehouse.BoundaryCoverage do
  @moduledoc """
  Every Mix project with a `lib` enables the boundary compiler or is named in
  the exemption file with a reason (`verification/FR-090`).

  The `boundary:` section of `.gatehouse.exs`: `exemptions:` (the file of
  `project<TAB>reason` rows, a project being a path or a path ending in `/*`)
  and `roots:` (a glob of the project directories).
  """

  alias Gatehouse.Config

  @settings [exemptions: "boundary_exemptions.tsv", roots: "{apps,packages}/*"]
  @compiler ~r/compilers:\s*\[\s*:boundary\b/

  defp settings(root) do
    given = root |> boundary_section() |> Keyword.take(Keyword.keys(@settings))
    Keyword.merge(@settings, given)
  end

  defp boundary_section(root), do: Config.section(:boundary, root)

  defp exemptions_path(root), do: settings(root)[:exemptions]

  defp read(text) do
    for line <- String.split(text, "\n"),
        String.trim(line) != "" and not String.starts_with?(String.trim(line), "#") do
      [project | reason] = String.split(line, "\t", parts: 2)
      {String.trim(project), reason |> Enum.join() |> String.trim()}
    end
  end

  defp covered?(mix_exs), do: Regex.match?(@compiler, mix_exs)

  defp projects(root, rows) do
    ([settings(root)[:roots]] ++ Enum.map(rows, &elem(&1, 0)))
    |> Enum.flat_map(&Path.wildcard(Path.join(root, &1)))
    |> Enum.filter(&(File.regular?(Path.join(&1, "mix.exs")) and File.dir?(Path.join(&1, "lib"))))
    |> Enum.map(&Path.relative_to(&1, root))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "The projects, relative to `root`, that enable the boundary compiler."
  @spec covered(String.t()) :: [String.t()]
  def covered(root \\ Config.root()), do: covered(root, projects(root, rows(root)))

  defp covered(root, projects),
    do: Enum.filter(projects, &covered?(File.read!(Path.join([root, &1, "mix.exs"]))))

  defp rows(root) do
    path = Path.join(root, exemptions_path(root))
    if File.regular?(path), do: read(File.read!(path)), else: []
  end

  @doc "`{:ok, report}` when every project is covered or exempt with a reason, else `{:error, report}`."
  @spec verdict(String.t()) :: {:ok | :error, String.t()}
  def verdict(root \\ Config.root()) do
    rows = rows(root)
    projects = projects(root, rows)
    covered = covered(root, projects)
    exempt = for {pattern, reason} <- rows, reason != "", do: pattern

    stale =
      Enum.uniq(for {pattern, _} <- rows, p <- covered, matches?(pattern, p), do: {pattern, p})

    blank = for {pattern, ""} <- rows, do: pattern
    uncovered = for p <- projects -- covered, not Enum.any?(exempt, &matches?(&1, p)), do: p

    problems =
      Enum.map(uncovered, &"  #{&1}: no boundary compiler and no exemption row") ++
        Enum.map(blank, &"  #{&1}: exemption row has no reason, the project stays uncovered") ++
        Enum.map(stale, fn {pattern, p} ->
          "  #{pattern}: stale row, #{p} enables the compiler"
        end)

    case problems do
      [] ->
        {:ok, "boundary coverage: #{length(projects)} projects, #{length(covered)} compile it"}

      lines ->
        {:error,
         "boundary coverage (verification/FR-090):\n" <>
           Enum.join(lines, "\n") <>
           "\nenable `compilers: [:boundary | Mix.compilers()]` or give the project a row with a reason in #{exemptions_path(root)}"}
    end
  end

  defp matches?(pattern, project) do
    case String.split_at(pattern, -2) do
      {dir, "/*"} -> Path.dirname(project) == dir
      _ -> pattern == project
    end
  end
end
