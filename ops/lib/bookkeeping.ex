defmodule Ops.Bookkeeping do
  @moduledoc """
  Ceilings and baselines as rows keyed by what they measure: parsing,
  rendering and the three-way merge git runs as the `bookkeeping` merge
  driver (`verification/FR-050`).

  Not compiled into any application: the merge driver runs it under plain
  `elixir`, so every reader loads this file with `Code.require_file/2`.

  | file | kind | key |
  |---|---|---|
  | `studio-surface.ceiling` | `:surface` | the path |
  | `bytes.ceiling` | `:bytes` | the path |
  | `options.ceiling` | `:bytes` | `options` |
  | `packages/*/surface.baseline` | `:package_surface` | the row; an `env` row, `env <file>` |
  | `prose.ceiling` | `:prose` | `kind\\|key`, a `block` row whole |
  | `test.ceiling` | `:keyed` | the first word (`lines`, `sync`, `unkeyed`, ...) |
  | any other `*.ceiling` | `:scalar` | the file |
  | `ops/baselines/*.tsv` | `:baseline` | the columns before the count |
  | `ops/baselines/pipeline_stages.tsv` | `:register` | the row; rows only join |

  A data row may end in `# change: <id>`, naming the OpenSpec change that
  wrote it.
  """

  @registers ~w(ops/baselines/pipeline_stages.tsv)
  @annotation ~r/\s+#\s*change:\s*(\S+)\s*$/
  @integer ~r/\A-?\d+\z/

  @type kind ::
          :surface | :bytes | :prose | :keyed | :scalar | :baseline | :register | :package_surface
  @type row :: %{
          key: String.t(),
          values: [String.t()],
          change: String.t() | nil,
          line: String.t()
        }
  @type doc :: %{
          path: String.t(),
          kind: kind(),
          header: [String.t()],
          rows: [{[String.t()], row()}],
          tail: [String.t()]
        }
  @doc "The pathspecs that select every ceiling and baseline."
  def pathspecs, do: ["*.ceiling", "ops/baselines/*.tsv", "packages/*/surface.baseline"]

  @doc "The kind of bookkeeping file `path` is, or `nil` when it is none."
  @spec kind(String.t()) :: kind() | nil
  def kind(path) do
    cond do
      path in @registers -> :register
      Path.basename(path) == "studio-surface.ceiling" -> :surface
      Path.basename(path) == "prose.ceiling" -> :prose
      Path.basename(path) in ["bytes.ceiling", "options.ceiling"] -> :bytes
      Path.basename(path) == "test.ceiling" -> :keyed
      Regex.match?(~r{(?:\A|/)packages/[^/]+/surface\.baseline\z}, path) -> :package_surface
      Path.extname(path) == ".ceiling" -> :scalar
      Regex.match?(~r{(?:\A|/)ops/baselines/[^/]+\.tsv\z}, path) -> :baseline
      true -> nil
    end
  end

  @doc "Whether a change on both sides of a merge is settled rather than left in conflict."
  def ceiling?(path), do: kind(path) in [:surface, :bytes, :prose, :keyed, :scalar]

  @doc """
  `text` as a document: the lines before the first row, each row with the
  comment lines that lead it, and the lines after the last row.
  `render/1` returns `text` byte for byte.
  """
  @spec parse(String.t(), String.t()) :: doc()
  def parse(path, text) do
    kind = kind(path) || raise ArgumentError, "#{path} is not a ceiling or a baseline"
    lines = String.split(text, "\n")
    {header, rest} = Enum.split_while(lines, &(not data?(&1)))

    {rows, lead} =
      Enum.reduce(rest, {[], []}, fn line, {rows, lead} ->
        if data?(line),
          do: {[{Enum.reverse(lead), row(kind, line)} | rows], []},
          else: {rows, [line | lead]}
      end)

    %{path: path, kind: kind, header: header, rows: Enum.reverse(rows), tail: Enum.reverse(lead)}
  end

  @doc "The text of a document."
  @spec render(doc()) :: String.t()
  def render(%{header: header, rows: rows, tail: tail}) do
    body = Enum.flat_map(rows, fn {lead, row} -> lead ++ [row.line] end)
    Enum.join(header ++ body ++ tail, "\n")
  end

  @doc "The rows of a document by key; a key written twice keeps its last row."
  @spec rows(doc()) :: %{String.t() => row()}
  def rows(%{rows: rows}), do: Map.new(rows, fn {_lead, row} -> {row.key, row} end)

  @doc "One data line as a row of `kind`."
  @spec row(kind(), String.t()) :: row()
  def row(kind, line) do
    {body, change} =
      case Regex.run(@annotation, line, return: :index) do
        [{at, _}, {id_at, id_len}] -> {binary_part(line, 0, at), binary_part(line, id_at, id_len)}
        nil -> {String.trim_trailing(line), nil}
      end

    {key, values} = key_values(kind, String.trim(body))
    %{key: key, values: values, change: change, line: line}
  end

  defp key_values(kind, body) when kind in [:surface, :bytes, :keyed] do
    [key | values] = String.split(body)
    {key, values}
  end

  defp key_values(:prose, "block|" <> _ = body), do: {body, []}

  defp key_values(:prose, body) do
    parts = String.split(body, "|")
    {Enum.join(Enum.drop(parts, -1), "|"), [List.last(parts)]}
  end

  defp key_values(:scalar, body), do: {"", [body]}

  defp key_values(:package_surface, "env " <> _ = body) do
    case String.split(body) do
      ["env", file, count] -> {"env " <> file, [count]}
      _ -> {body, []}
    end
  end

  defp key_values(:package_surface, body), do: {body, []}
  defp key_values(:register, body), do: {body, []}

  defp key_values(:baseline, body) do
    parts = String.split(body, "\t")

    if length(parts) > 1 and Regex.match?(@integer, List.last(parts)),
      do: {Enum.join(Enum.drop(parts, -1), "\t"), [List.last(parts)]},
      else: {body, []}
  end

  defp data?(line) do
    trimmed = String.trim(line)
    trimmed != "" and not String.starts_with?(trimmed, "#")
  end

  @doc "A field's value as a number, or `nil` for `-` and anything else."
  def number(value) do
    case Float.parse(value) do
      {number, ""} -> number
      _ -> nil
    end
  end

  @doc """
  git's merge-driver contract (`%O %A %B %P %L`): merges `base`, `ours`
  and `theirs` as `path`, writes the result over `ours` and returns 0, or 1
  when a row is left in conflict.
  """
  def merge_files(base, ours, theirs, path, marker \\ 7) do
    {status, text} = merge(path, File.read!(base), File.read!(ours), File.read!(theirs), marker)
    File.write!(ours, text)
    if status == :ok, do: 0, else: 1
  end

  @doc """
  The three-way merge of one file as rows keyed by what they measure:
  `{:ok, text}`, or `{:conflict, text}` where only the rows that could not
  be settled carry markers of length `marker`. A row changed on one side
  takes that side; on both sides, a count (a scalar ceiling, or a
  `test.ceiling` row other than `wall`) takes ours + theirs - base, any other
  ceiling takes the lower value of each field, and a baseline conflicts. Comment lines changed on both sides keep
  both sides' lines. Rows keep the order of `ours`; when both
  sides are sorted by key, so is the result.
  """
  @spec merge(String.t(), String.t(), String.t(), String.t(), pos_integer()) ::
          {:ok, String.t()} | {:conflict, String.t()}
  def merge(path, base, ours, theirs, marker \\ 7) do
    [b, o, t] = Enum.map([base, ours, theirs], &parse(path, &1))
    header = merge_lines(b.header, o.header, t.header)
    tail = merge_lines(b.tail, o.tail, t.tail)
    [rb, ro, rt] = Enum.map([b, o, t], &rows/1)
    leads = Map.merge(leads(t), leads(o))

    {lines, settled?} =
      o
      |> order(t)
      |> Enum.flat_map_reduce(true, fn key, ok? ->
        case merge_row(o.kind, rb[key], ro[key], rt[key]) do
          nil -> {[], ok?}
          {:conflict, rows} -> {conflict(rows, marker, path), false}
          row -> {Map.get(leads, key, []) ++ [row.line], ok?}
        end
      end)

    text = Enum.join(header ++ lines ++ tail, "\n")
    if settled?, do: {:ok, text}, else: {:conflict, text}
  end

  defp keys(doc), do: doc.rows |> Enum.map(fn {_, row} -> row.key end) |> Enum.uniq()

  defp order(ours, theirs) do
    {mine, others} = {keys(ours), keys(theirs)}

    if mine == Enum.sort(mine) and others == Enum.sort(others) do
      Enum.sort(Enum.uniq(mine ++ others))
    else
      interleave(mine, others)
    end
  end

  defp interleave(mine, others) do
    seen = MapSet.new(mine)

    {after_key, _anchor} =
      Enum.reduce(others, {%{}, nil}, fn key, {acc, anchor} ->
        if MapSet.member?(seen, key),
          do: {acc, key},
          else: {Map.update(acc, anchor, [key], &(&1 ++ [key])), anchor}
      end)

    Map.get(after_key, nil, []) ++ Enum.flat_map(mine, &[&1 | Map.get(after_key, &1, [])])
  end

  defp leads(doc), do: Map.new(doc.rows, fn {lead, row} -> {row.key, lead} end)

  defp merge_row(kind, base, ours, theirs) do
    cond do
      same?(ours, theirs) -> ours || theirs
      same?(ours, base) -> theirs
      same?(theirs, base) -> ours
      count?(kind, ours || theirs) -> add(kind, base, ours, theirs)
      kind in [:surface, :bytes, :prose, :keyed, :scalar] -> lower(kind, ours, theirs)
      true -> {:conflict, {ours, theirs}}
    end
  end

  defp same?(nil, nil), do: true
  defp same?(nil, _), do: false
  defp same?(_, nil), do: false
  defp same?(a, b), do: a.values == b.values and a.change == b.change

  defp count?(:scalar, _row), do: true
  defp count?(:keyed, row), do: row.key != "wall"
  defp count?(_kind, _row), do: false

  defp add(_kind, _base, nil, row), do: row
  defp add(_kind, _base, row, nil), do: row

  defp add(kind, base, ours, theirs) do
    was = if base, do: base.values, else: Enum.map(ours.values, fn _ -> "0" end)
    higher = if first_number(theirs.values) > first_number(ours.values), do: theirs, else: ours

    values =
      [ours.values, theirs.values, was, higher.values]
      |> Enum.zip_with(fn [a, b, c, kept] ->
        case Enum.map([a, b, c], &integer_or_number/1) do
          [x, y, z] when is_number(x) and is_number(y) and is_number(z) ->
            render_number(max(0, x + y - z))

          _ ->
            kept
        end
      end)

    if values == higher.values,
      do: higher,
      else: %{higher | values: values, line: line(kind, higher.key, values, higher.change)}
  end

  defp first_number(values), do: Enum.find_value(values, 0, &integer_or_number/1)

  defp integer_or_number(value) do
    case Integer.parse(value) do
      {integer, ""} -> integer
      _ -> number(value)
    end
  end

  defp render_number(value) when is_integer(value), do: Integer.to_string(value)
  defp render_number(value), do: :erlang.float_to_binary(value * 1.0, [:short])

  defp lower(_kind, nil, row), do: row
  defp lower(_kind, row, nil), do: row

  defp lower(kind, ours, theirs) do
    values =
      Enum.zip_with(ours.values, theirs.values, fn a, b ->
        case {number(a), number(b)} do
          {nil, _} -> b
          {_, nil} -> a
          {x, y} when y < x -> b
          _ -> a
        end
      end)

    change = ours.change || theirs.change

    cond do
      values == ours.values and change == ours.change -> ours
      values == theirs.values and change == theirs.change -> theirs
      true -> %{ours | values: values, change: change, line: line(kind, ours.key, values, change)}
    end
  end

  defp line(kind, key, values, change) do
    body =
      case kind do
        :surface -> Enum.join([key | values], " ")
        :bytes -> Enum.join([key | values], " ")
        :keyed -> Enum.join([key | values], " ")
        :prose -> Enum.join([key | values], "|")
        :scalar -> Enum.join(values)
      end

    if change, do: "#{body}  # change: #{change}", else: body
  end

  defp conflict({ours, theirs}, marker, path) do
    [String.duplicate("<", marker) <> " ours"] ++
      line_of(ours) ++
      [String.duplicate("=", marker)] ++
      line_of(theirs) ++
      [String.duplicate(">", marker) <> " theirs; re-measure: #{remeasure(path)}"]
  end

  defp remeasure(path) do
    case Path.basename(path) do
      "domain_graph.tsv" -> "mix run --no-start ops/scripts/domain_graph.exs --write-baseline"
      "hand_made_test_lines.tsv" -> "Axonn.Examples.HandMade.write!/1"
      "boundary_opt_outs.tsv" -> "mix run --no-start ops/scripts/boundary_opt_outs.exs --write"
      _ -> "the tool that writes #{path}"
    end
  end

  defp line_of(nil), do: []
  defp line_of(row), do: [row.line]

  defp merge_lines(base, ours, theirs) do
    cond do
      ours == theirs -> ours
      ours == base -> theirs
      theirs == base -> ours
      true -> union(base, ours, theirs)
    end
  end

  defp union(base, ours, theirs) do
    dir = Path.join(System.tmp_dir!(), "bookkeeping-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)

    try do
      paths =
        for {name, lines} <- [ours: ours, base: base, theirs: theirs] do
          path = Path.join(dir, Atom.to_string(name))
          File.write!(path, Enum.join(lines, "\n") <> "\n")
          path
        end

      {text, _} = System.cmd("git", ["merge-file", "-p", "--union" | paths])
      text |> String.replace_suffix("\n", "") |> String.split("\n")
    after
      File.rm_rf!(dir)
    end
  end
end
