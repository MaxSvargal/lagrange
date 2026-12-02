defmodule Gatehouse.DocRules.Limits do
  @moduledoc """
  The byte rows of the agent docs. A row keyed by a path limits that doc;
  a row keyed by a glob is a pool, one limit for the sum of every doc it
  matches (`verification/FR-1091`), and a doc two rows match fails naming
  both. A doc the `cold:` globs match has no row and is not measured
  (`verification/FR-056`). A doc over its row, or with none, is reported
  only when the run's diff touches a doc the row measures
  (`verification/FR-1092`); a doc the `hot:` globs match fails instead
  when the diff touches it (`verification/FR-1094`). A write lowers a row
  only past two bands of its kind (`verification/FR-1090`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Bookkeeping, Glob, Touched}

  @type row :: %{key: String.t(), limit: non_neg_integer(), members: [String.t()]}
  @type outcome :: %{notes: [String.t()], failures: [String.t()]}

  @doc "Whether a row key is a glob, a pool of every doc it matches."
  @spec glob?(String.t()) :: boolean()
  def glob?(key), do: String.contains?(key, ["*", "?", "{", "["])

  @doc "The docs of `docs` that no `cold` glob matches."
  @spec warm([{String.t(), String.t()}], [String.t()]) :: [{String.t(), String.t()}]
  def warm(docs, []), do: docs
  def warm(docs, cold), do: Enum.reject(docs, &Glob.match?(cold, elem(&1, 0)))

  @doc "The paths of `paths` that `key`, a path or a glob, measures."
  @spec members(String.t(), [String.t()]) :: [String.t()]
  def members(key, paths) do
    if glob?(key),
      do: Enum.filter(paths, &Glob.match?(key, &1)),
      else: Enum.filter(paths, &(&1 == key))
  end

  @doc """
  The notes and failures of `docs` against `ceilings` (`%{key => bytes}`),
  read from `file`. `opts`: `touched:` (`Gatehouse.Touched.t()`, default
  `:all`) and `hot:` (globs, default none).
  """
  @spec check(
          [{String.t(), String.t()}],
          %{String.t() => non_neg_integer()},
          String.t(),
          keyword()
        ) ::
          outcome()
  def check(docs, ceilings, file, opts \\ []) do
    touched = Keyword.get(opts, :touched, :all)
    hot = Keyword.get(opts, :hot, [])
    sizes = Map.new(docs, fn {path, text} -> {path, byte_size(text)} end)
    paths = Enum.map(docs, &elem(&1, 0))

    rows =
      for {key, limit} <- Enum.sort(ceilings),
          do: %{key: key, limit: limit, members: members(key, paths)}

    held =
      Enum.group_by(
        for(row <- rows, path <- row.members, do: {path, row.key}),
        &elem(&1, 0),
        &elem(&1, 1)
      )

    unrowed =
      for path <- paths,
          not Map.has_key?(held, path),
          Touched.any?(touched, [path]),
          do: {:note, "#{path}: #{sizes[path]} bytes and no row in #{file}"}

    found = overlaps(held, file) ++ overruns(rows, sizes, file, touched, hot) ++ unrowed

    %{
      failures: for({:failure, line} <- found, do: line),
      notes: for({:note, line} <- found, do: line)
    }
  end

  defp overlaps(held, file) do
    for {path, [_, _ | _] = keys} <- Enum.sort(held),
        do:
          {:failure,
           "#{path} is in #{length(keys)} rows of #{file}: " <>
             Enum.map_join(keys, " and ", &"`#{&1}`") <> "; keep one"}
  end

  defp overruns(rows, sizes, file, touched, hot) do
    for row <- rows,
        row.members != [] and Touched.any?(touched, row.members),
        size = row.members |> Enum.map(&sizes[&1]) |> Enum.sum(),
        size > row.limit,
        do: over(row, size, file, hot?(hot, touched, row.members))
  end

  defp measured(key) do
    if key == Gatehouse.Measured.page(),
      do:
        "; keep one line per heading: `mix gatehouse.measured HEADING DATE LINE` moves the record to the year file",
      else: ""
  end

  defp hot?([], _touched, _members), do: false
  defp hot?(_hot, :all, _members), do: false
  defp hot?(hot, _touched, members), do: Enum.any?(members, &Glob.match?(hot, &1))

  defp over(row, size, file, hot?) do
    what =
      if glob?(row.key),
        do:
          "#{row.key}: #{size} bytes in #{length(row.members)} docs, over its row of #{row.limit} in #{file}",
        else:
          "#{row.key}: #{size} bytes, over its row of #{row.limit} in #{file}" <>
            measured(row.key)

    if hot?,
      do:
        {:failure,
         what <> "; every session loads it: trim it, or raise the row with `# change: <id>`"},
      else: {:note, what}
  end

  @doc """
  `text`, a bytes row file, with each row more than two `band`s above its
  measure lowered to the measure plus one band, the rows measuring no doc
  of `sizes` (`%{path => bytes}`) dropped; no row is raised or added.
  """
  @spec lower(
          String.t(),
          %{String.t() => non_neg_integer()},
          Bookkeeping.band() | non_neg_integer()
        ) ::
          String.t()
  def lower(text, sizes, band \\ 0) do
    paths = Map.keys(sizes)

    text
    |> String.split("\n")
    |> Enum.flat_map(fn line -> lower_row(line, sizes, paths, band) end)
    |> Enum.join("\n")
  end

  defp lower_row(line, sizes, paths, band) do
    trimmed = String.trim(line)

    if trimmed == "" or String.starts_with?(trimmed, "#") do
      [line]
    else
      row = Bookkeeping.row(:bytes, line)

      case members(row.key, paths) do
        [] ->
          []

        members ->
          [
            Bookkeeping.lower_line(
              :bytes,
              row,
              members |> Enum.map(&sizes[&1]) |> Enum.sum(),
              band
            )
          ]
      end
    end
  end

  @doc "Whether a row key of a bytes file measures a doc of `paths`."
  @spec held?(String.t(), [String.t()]) :: boolean()
  def held?(key, paths), do: members(key, paths) != []
end
