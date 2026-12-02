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
  @dated ~r/^(\d{4}-\d{2}-\d{2})-(.+)$/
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

  # The names of the archived changes (`coding-loop/FR-464`): the `change`
  # column of the index together with the archive's folder names less their
  # date prefix, so a folder whose row is not written yet still counts.
  @doc false
  @spec changes(Path.t()) :: [String.t()]
  def changes(root) do
    full = Path.join(root, path(root))
    archive = Path.dirname(full)

    rows = if File.exists?(full), do: full |> File.read!() |> names(), else: []

    dirs =
      for {:ok, names} <- [File.ls(archive)],
          name <- names,
          File.dir?(Path.join(archive, name)),
          do: undated(name)

    Enum.uniq(rows ++ dirs)
  end

  defp undated(name) do
    case Regex.run(@dated, name) do
      [_, _date, change] -> change
      nil -> name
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

    archive
    |> File.ls!()
    |> Enum.filter(&File.dir?(Path.join(archive, &1)))
    |> Enum.map(&{&1, files(Path.join(archive, &1))})
    |> render_changes()
  end

  defp files(dir) do
    specs =
      for spec <- dir |> Path.join("specs/**/spec.md") |> Path.wildcard(),
          into: %{},
          do: {Path.relative_to(spec, dir), File.read!(spec)}

    for name <- [".openspec.yaml", "proposal.md"],
        {:ok, text} <- [File.read(Path.join(dir, name))],
        into: specs,
        do: {name, text}
  end

  # `render/1` over changes already read: `{directory name, files}`, where `files` maps a
  # path under the change's directory to its text. It reads no disk.
  @doc false
  @spec render_changes([{String.t(), %{Path.t() => String.t()}}]) :: String.t()
  def render_changes(changes) do
    rows =
      changes
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(fn {name, files} -> row(name, files) end)

    Enum.map_join([@columns | rows], "", &(Enum.join(&1, "\t") <> "\n"))
  end

  defp row(name, files) do
    {date, change} =
      case Regex.run(@dated, name) do
        [_, date, change] -> {date, change}
        nil -> {"", name}
      end

    deltas =
      for {"specs/" <> spec, body} <- Enum.sort(files), Path.basename(spec) == "spec.md" do
        {Path.dirname(spec), body}
      end

    ids = deltas |> Enum.flat_map(fn {_, body} -> ids(body) end)
    column = fn kind -> ids |> Keyword.get_values(kind) |> Enum.uniq() |> Enum.join(",") end

    [
      date,
      change,
      level(files[".openspec.yaml"]),
      Enum.map_join(deltas, ",", &elem(&1, 0)),
      column.(:added),
      column.(:modified),
      column.(:removed),
      column.(:renamed),
      why(files["proposal.md"])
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

  defp level(nil), do: ""

  defp level(yaml) do
    case Regex.run(~r/^level:\s*(\S+)/m, yaml) do
      [_, level] -> level
      nil -> ""
    end
  end

  defp why(nil), do: ""

  defp why(proposal) do
    case Regex.run(~r/^## Why\s*\n(.*?)(?=^## |\z)/ms, proposal) do
      [_, section] -> sentence(section)
      nil -> ""
    end
  end

  defp sentence(section) do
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
  end
end
