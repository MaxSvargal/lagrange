defmodule Gatehouse.OpenSpec.ArchiveIndex do
  @moduledoc """
  The change archive's `INDEX.tsv`: one row per archived change with its
  date, level, capabilities, the requirement ids its deltas add, modify,
  remove or rename, and its Why's first sentence. Fails when the file differs
  from what `write/1` would write (`verification/FR-075`).
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @columns ~w(date change level capabilities added modified removed renamed why)
  @sections %{
    "ADDED" => :added,
    "MODIFIED" => :modified,
    "REMOVED" => :removed,
    "RENAMED" => :renamed
  }
  @fix "run `mix gatehouse.openspec.archive_index --write`"

  @impl true
  def findings(root) do
    path = path(root)
    full = Path.join(root, path)

    cond do
      not File.dir?(Path.dirname(full)) ->
        []

      not File.exists?(full) ->
        [%Finding{rule: "archive index", file: path, message: "missing; #{@fix}"}]

      true ->
        stale(path, File.read!(full), render(root))
    end
  end

  defp stale(_path, same, same), do: []

  defp stale(path, written, expected) do
    written = rows_by_change(written)
    expected = rows_by_change(expected)

    differing =
      for {change, row} <- expected, written[change] != row do
        if Map.has_key?(written, change), do: "#{change} is stale", else: "#{change} has no row"
      end

    gone = for change <- Map.keys(written) -- Map.keys(expected), do: "#{change} is gone"
    differing = differing ++ gone

    differing = if differing == [], do: ["its order or header differs"], else: differing

    for message <- differing,
        do: %Finding{rule: "archive index", file: path, message: "#{message}; #{@fix}"}
  end

  defp rows_by_change(text) do
    for line <- text |> String.split("\n", trim: true) |> Enum.drop(1),
        [date, change | _] = String.split(line, "\t"),
        into: %{},
        do: {"#{date}-#{change}", line}
  end

  @doc "The index's path under `root`."
  @spec path(Path.t()) :: Path.t()
  def path(root) do
    Path.join([
      Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root]),
      "archive",
      "INDEX.tsv"
    ])
  end

  # The names of the archived changes: the `change` column of the index,
  # or, with no index, the archive's folder names less their date prefix.
  @doc false
  @spec changes(Path.t()) :: [String.t()]
  def changes(root) do
    full = Path.join(root, path(root))

    cond do
      File.exists?(full) -> full |> File.read!() |> names()
      File.dir?(Path.dirname(full)) -> root |> render() |> names()
      true -> []
    end
  end

  defp names(text) do
    for line <- text |> String.split("\n", trim: true) |> Enum.drop(1),
        [_date, change | _] = String.split(line, "\t"),
        do: change
  end

  @doc "Writes the index from the archive."
  @spec write(Path.t()) :: :ok
  def write(root), do: File.write!(Path.join(root, path(root)), render(root))

  @doc "The index's text: a header and one row per archived change, sorted by directory."
  @spec render(Path.t()) :: String.t()
  def render(root) do
    archive = Path.join(root, Path.dirname(path(root)))

    rows =
      archive
      |> File.ls!()
      |> Enum.filter(&File.dir?(Path.join(archive, &1)))
      |> Enum.sort()
      |> Enum.map(&row(Path.join(archive, &1), &1))

    Enum.map_join([@columns | rows], "", &(Enum.join(&1, "\t") <> "\n"))
  end

  defp row(dir, name) do
    {date, change} =
      case Regex.run(~r/^(\d{4}-\d{2}-\d{2})-(.+)$/, name) do
        [_, date, change] -> {date, change}
        nil -> {"", name}
      end

    deltas =
      for spec <- dir |> Path.join("specs/**/spec.md") |> Path.wildcard() |> Enum.sort() do
        capability = spec |> Path.relative_to(Path.join(dir, "specs")) |> Path.dirname()
        {capability, File.read!(spec)}
      end

    ids = deltas |> Enum.flat_map(fn {_, body} -> ids(body) end)
    column = fn kind -> ids |> Keyword.get_values(kind) |> Enum.uniq() |> Enum.join(",") end

    [
      date,
      change,
      level(dir),
      Enum.map_join(deltas, ",", &elem(&1, 0)),
      column.(:added),
      column.(:modified),
      column.(:removed),
      column.(:renamed),
      why(dir)
    ]
  end

  defp ids(body) do
    body
    |> String.split("\n")
    |> Enum.reduce({nil, []}, fn line, {section, acc} ->
      cond do
        match = Regex.run(~r/^## (\w+) Requirements/, line) ->
          {@sections[Enum.at(match, 1)], acc}

        section && Regex.match?(~r/^(### Requirement:|- FROM:)/, line) ->
          case Regex.run(~r/`([\w.\/-]*FR-\d+\w*)`/, line) do
            [_, id] -> {section, [{section, id} | acc]}
            nil -> {section, acc}
          end

        true ->
          {section, acc}
      end
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp level(dir) do
    case File.read(Path.join(dir, ".openspec.yaml")) do
      {:ok, yaml} ->
        case Regex.run(~r/^level:\s*(\S+)/m, yaml) do
          [_, level] -> level
          nil -> ""
        end

      {:error, _} ->
        ""
    end
  end

  defp why(dir) do
    with {:ok, proposal} <- File.read(Path.join(dir, "proposal.md")),
         [_, section] <- Regex.run(~r/^## Why\s*\n(.*?)(?=^## |\z)/ms, proposal) do
      paragraph =
        section
        |> String.split(~r/\n\s*\n/, trim: true)
        |> Enum.find("", &(String.trim(&1) != ""))
        |> String.split()
        |> Enum.join(" ")

      case Regex.run(~r/^(.+?[.!?])(?=\s|$)/, paragraph) do
        [_, sentence] -> sentence
        nil -> paragraph
      end
    else
      _ -> ""
    end
  end
end
