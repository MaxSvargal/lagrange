defmodule Gatehouse.Bookkeeping do
  @moduledoc """
  Ceilings and baselines as rows keyed by what they measure: parsing,
  rendering and the three-way merge git runs as the `bookkeeping` merge
  driver (`verification/FR-050`).

  The `bookkeeping:` section of `.gatehouse.exs` is read by `settings/1`.
  """

  @annotation ~r/\s+#\s*((?:(?:change|owner|until|forced):\s*\S+\s*)+)$/
  @note ~r/(change|owner|until|forced):\s*(\S+)/
  @integer ~r/\A-?\d+\z/
  @ceilings [:surface, :bytes, :prose, :keyed, :scalar]
  @history [:register, :ledger]
  @defaults [
    kinds: [
      keyed: [
        "**/test.ceiling",
        "**/time.ceiling",
        "**/complexity.ceiling",
        "**/hand_lines.ceiling",
        "**/unchecked_rules.ceiling"
      ],
      scalar: ["**/*.ceiling"]
    ],
    hints: %{},
    ratchets: [],
    notice_days: 3,
    warn_days: 30,
    cliff: 200
  ]
  @default_ratchets [
    {["**/hand_lines.ceiling"], owner: "lagrange_test_kit", ratchet: :down},
    {["**/access.matrix"], owner: "lagrange_resource", ratchet: :down},
    {["**/unchecked_rules.ceiling"], ratchet: :down}
  ]
  @default_kinds [lock: ["**/access.matrix"], register: ["**/derived.lock"]]

  @type kind ::
          :surface
          | :bytes
          | :prose
          | :keyed
          | :scalar
          | :baseline
          | :register
          | :ledger
          | :lock
          | :package_surface
  @type settings :: %{
          kinds: [{kind(), Regex.t()}],
          globs: [String.t()],
          hints: map(),
          ratchets: [{Regex.t(), [String.t()], keyword()}],
          ratchet_table: boolean(),
          notice_days: non_neg_integer(),
          warn_days: non_neg_integer(),
          cliff: non_neg_integer()
        }
  @type band :: {non_neg_integer(), non_neg_integer()}
  @type row :: %{
          key: String.t(),
          values: [String.t()],
          change: String.t() | nil,
          owner: String.t() | nil,
          until: String.t() | nil,
          forced: String.t() | nil,
          line: String.t()
        }
  @type doc :: %{
          path: String.t(),
          kind: kind(),
          header: [String.t()],
          rows: [{[String.t()], row()}],
          tail: [String.t()]
        }

  @doc "The `kinds:` of a project that names none."
  def default_kinds, do: @defaults[:kinds]

  @doc """
  The `bookkeeping:` section of the project at `root`, cached until `.gatehouse.exs` changes.

  The `bookkeeping:` section of `.gatehouse.exs` names each file's kind by
  globs, first match wins (`kinds:`), and the command that re-measures a
  baseline left in conflict (`hints:`, by path or basename):

  | kind | key |
  |---|---|
  | `:surface`, `:bytes`, `:keyed` | the first word |
  | `:prose` | `kind\\|key`, a `block` row whole |
  | `:scalar` | the file |
  | `:package_surface` | the row; an `env` or `dslerror` row, `<kind> <file>` |
  | `:baseline` | the tab-separated columns before the count |
  | `:register` | the row; rows only join |
  | `:ledger` | the first two tab-separated columns |
  | `:lock` | the tab-separated columns before the digest |

  A data row may end in `# change: <id>`, naming the change that wrote it,
  and a debt row in `# owner: <handle or change id> until: <date>`
  (`testing/FR-929`). `ratchets:` lists `{globs, options}`, first match
  wins: each file's `owner:`, and `debt: true`, a `band: {pct, floor}`, a `headroom:` (a count) or
  `ratchet: :down` (`testing/FR-930`, `verification/FR-1090`).
  `notice_days:` (default 3) is how many days before its end a debt row or
  a step's warning is named (`verification/FR-9153`); `warn_days:` (default
  30) how many days before its end a group of debt rows is reported
  (`testing/FR-1070`), and `cliff:` (default 200) how many rows one end
  date may hold across the debt files before it is reported
  (`testing/FR-1071`). After the
  project's entries, `**/hand_lines.ceiling` and `**/unchecked_rules.ceiling` are always
  `ratchet: :down` limits (`testing/FR-1263`), and after the project's `kinds:`,
  `**/access.matrix` is a `:lock` that only tightens without a change
  (`verification/FR-1234`) and `**/derived.lock` a `:register`
  (`verification/FR-1236`). The merge
  driver runs under plain `elixir`, so the section is read from the file
  without validating the rest of it.
  """
  @spec settings(Path.t()) :: settings()
  def settings(root \\ Gatehouse.Config.root()) do
    file = Gatehouse.Config.path(root)
    stamp = File.stat(file, time: :posix)
    key = {__MODULE__, Path.expand(root)}

    case :persistent_term.get(key, nil) do
      {^stamp, settings} ->
        settings

      _ ->
        section =
          if File.regular?(file),
            do: file |> Code.eval_file() |> elem(0) |> Keyword.get(:bookkeeping, []),
            else: []

        settings = build(section)
        :persistent_term.put(key, {stamp, settings})
        settings
    end
  end

  @doc "A `bookkeeping:` section compiled."
  @spec build(keyword()) :: settings()
  def build(section) do
    section = Keyword.validate!(section, @defaults)
    kinds = Keyword.fetch!(section, :kinds) ++ @default_kinds

    %{
      kinds: Enum.map(kinds, fn {kind, globs} -> {kind, Gatehouse.Glob.to_regex(globs)} end),
      globs: kinds |> Enum.flat_map(&List.wrap(elem(&1, 1))) |> Enum.filter(&is_binary/1),
      hints: Keyword.fetch!(section, :hints),
      ratchet_table: Keyword.fetch!(section, :ratchets) != [],
      notice_days: Keyword.fetch!(section, :notice_days),
      warn_days: Keyword.fetch!(section, :warn_days),
      cliff: Keyword.fetch!(section, :cliff),
      ratchets:
        Enum.map(Keyword.fetch!(section, :ratchets) ++ @default_ratchets, fn {globs, options} ->
          {Gatehouse.Glob.to_regex(globs), List.wrap(globs), options}
        end)
    }
  end

  # The `ratchets:` options of the first entry whose globs select `path`, or `nil`.
  @doc false
  @spec ratchet(String.t(), settings()) :: keyword() | nil
  def ratchet(path, settings \\ settings()) do
    Enum.find_value(settings.ratchets, fn {regex, _globs, options} ->
      Regex.match?(regex, path) && options
    end)
  end

  @doc "The git pathspecs that select every ceiling and baseline."
  def pathspecs(settings \\ settings()), do: Enum.map(settings.globs, &(":(glob)" <> &1))

  @doc "The kind of bookkeeping file `path` is, or `nil` when it is none."
  @spec kind(String.t(), settings()) :: kind() | nil
  def kind(path, settings \\ settings()) do
    Enum.find_value(settings.kinds, fn {kind, regex} -> Regex.match?(regex, path) && kind end)
  end

  @doc "Whether a change on both sides of a merge is settled rather than left in conflict."
  def ceiling?(path, settings \\ settings()), do: kind(path, settings) in @ceilings

  @doc """
  `text` as a document: the lines before the first row, each row with the
  comment lines that lead it, and the lines after the last row.
  `render/1` returns `text` byte for byte.
  """
  @spec parse(String.t(), String.t(), settings()) :: doc()
  def parse(path, text, settings \\ settings()) do
    kind = kind(path, settings) || raise ArgumentError, "#{path} is not a ceiling or a baseline"
    parse_as(kind, path, text)
  end

  defp parse_as(kind, path, text) do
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

  @doc """
  The rows of `text`, a file of `kind`, whose key `held` (the keys that
  still hold, or a predicate on a key) does not hold, and `text` without
  those row lines, every other line byte for byte (`testing/FR-303`). A
  `:register` or `:ledger` file records history, so none of its rows is
  stale.
  """
  @spec stale(kind(), String.t(), Enumerable.t() | (String.t() -> boolean())) ::
          {[row()], String.t()}
  def stale(kind, text, _held) when kind in @history, do: {[], text}

  def stale(kind, text, held) do
    held? = if is_function(held, 1), do: held, else: &Enum.member?(held, &1)
    %{header: header, rows: rows, tail: tail} = parse_as(kind, "", text)
    gone = for {_lead, row} <- rows, not held?.(row.key), do: row

    body =
      Enum.flat_map(rows, fn {lead, row} ->
        if held?.(row.key), do: lead ++ [row.line], else: lead
      end)

    {gone, Enum.join(header ++ body ++ tail, "\n")}
  end

  @doc "The rows of a document by key; a key written twice keeps its last row."
  @spec rows(doc()) :: %{String.t() => row()}
  def rows(%{rows: rows}), do: Map.new(rows, fn {_lead, row} -> {row.key, row} end)

  @doc "One data line as a row of `kind`."
  @spec row(kind(), String.t()) :: row()
  def row(kind, line) do
    {body, notes} =
      case Regex.run(@annotation, line, return: :index) do
        [{at, _}, {notes_at, notes_len}] ->
          notes = binary_part(line, notes_at, notes_len)

          {binary_part(line, 0, at),
           Map.new(Regex.scan(@note, notes, capture: :all_but_first), &List.to_tuple/1)}

        nil ->
          {String.trim_trailing(line), %{}}
      end

    {key, values} = key_values(kind, String.trim(body))

    %{
      key: key,
      values: values,
      change: notes["change"],
      owner: notes["owner"],
      until: notes["until"],
      forced: notes["forced"],
      line: line
    }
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

  defp key_values(:package_surface, body) do
    case String.split(body) do
      [kind, file, count] when kind in ["env", "dslerror"] -> {kind <> " " <> file, [count]}
      _ -> {body, []}
    end
  end

  defp key_values(:register, body), do: {body, []}

  defp key_values(:ledger, body) do
    case String.split(body, "\t", parts: 3) do
      [change, test, live] -> {change <> "\t" <> test, [live]}
      _ -> {body, []}
    end
  end

  defp key_values(:lock, body) do
    case body |> String.split("\t") |> Enum.reject(&(&1 == "")) do
      [_ | [_ | _]] = parts -> {Enum.join(Enum.drop(parts, -1), "\t"), [List.last(parts)]}
      _ -> {body, []}
    end
  end

  defp key_values(:baseline, body) do
    parts = String.split(body, "\t")

    if length(parts) > 1 and Regex.match?(@integer, List.last(parts)),
      do: {Enum.join(Enum.drop(parts, -1), "\t"), [List.last(parts)]},
      else: {body, []}
  end

  @doc """
  The band of a `ratchets:` entry's options (`verification/FR-1090`):
  `band: {pct, floor}` as given, `headroom: n` as `{0, n}`, and
  `ratchet: :down` or no entry as `{0, 0}`.
  """
  @spec band(keyword() | nil) :: band()
  def band(nil), do: {0, 0}

  def band(options) do
    cond do
      match?({_, _}, options[:band]) -> options[:band]
      is_integer(options[:headroom]) -> {0, options[:headroom]}
      true -> {0, 0}
    end
  end

  # The width of `band` at `measure`: its percentage of the measure,
  # rounded up, or its floor, whichever is larger.
  @doc false
  @spec band_width(band() | non_neg_integer(), number()) :: number()
  def band_width(floor, measure) when is_integer(floor), do: band_width({0, floor}, measure)

  def band_width({pct, floor}, measure) when is_integer(measure),
    do: max(div(pct * measure + 99, 100), floor)

  def band_width({pct, floor}, measure), do: max(Float.ceil(pct * measure / 100, 2), floor)

  # The line of `row`, a row of `kind`, with its count lowered to `measure`
  # plus one band when the row exceeds the measure by more than two bands,
  # and never raised; every other byte, its owner and date among them, kept
  # (`testing/FR-930`, `verification/FR-1090`). `band` is a `{pct, floor}`
  # or a headroom count, read as `{0, count}`.
  @doc false
  @spec lower_line(kind(), row(), number(), band() | non_neg_integer()) :: String.t()
  def lower_line(kind, %{values: values, line: line}, measure, band \\ 0) do
    width = band_width(band, measure)

    case values |> List.first("") |> integer_or_number() do
      count when is_number(count) and count - measure > 2 * width ->
        put_count(kind, line, measure + width)

      _ ->
        line
    end
  end

  # `line`, a data line of `kind`, with its count set to `count` and every
  # other byte kept.
  @doc false
  @spec put_count(kind(), String.t(), number()) :: String.t()
  def put_count(kind, line, count),
    do: String.replace(line, count_at(kind), "\\g{1}#{render_number(count)}", global: false)

  defp count_at(:scalar), do: ~r/^(\s*)-?\d+(?:\.\d+)?/
  defp count_at(:baseline), do: ~r/^(.*\t)-?\d+(?=\s*(?:#.*)?$)/
  defp count_at(_kind), do: ~r/^(\s*\S+\s+)-?\d+(?:\.\d+)?/

  @doc false
  @spec numbered(kind(), String.t()) :: [{pos_integer(), row()}]
  def numbered(kind, text) do
    for {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
        data?(line),
        do: {n, row(kind, line)}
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
  def merge_files(base, ours, theirs, path, marker \\ 7, settings \\ settings()) do
    {status, text} =
      merge(path, File.read!(base), File.read!(ours), File.read!(theirs), marker, settings)

    File.write!(ours, text)
    if status == :ok, do: 0, else: 1
  end

  @doc """
  The three-way merge of one file as rows keyed by what they measure:
  `{:ok, text}`, or `{:conflict, text}` where only the rows that could not
  be settled carry markers of length `marker`. A row changed on one side
  takes that side; on both sides, a count (a scalar ceiling, or a
  `test.ceiling` row other than `wall`) takes ours + theirs - base, any other
  ceiling takes the lower value of each field, and a baseline, ledger or lock row conflicts. Comment lines changed on both sides keep
  both sides' lines. Rows keep the order of `ours`; when both
  sides are sorted by key, so is the result.
  """
  @spec merge(String.t(), String.t(), String.t(), String.t(), pos_integer(), settings()) ::
          {:ok, String.t()} | {:conflict, String.t()}
  def merge(path, base, ours, theirs, marker \\ 7, settings \\ settings()) do
    [b, o, t] = Enum.map([base, ours, theirs], &parse(path, &1, settings))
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
          {:conflict, rows} -> {conflict(rows, marker, path, settings.hints), false}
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
      kind in @ceilings -> lower(kind, ours, theirs)
      true -> {:conflict, {ours, theirs}}
    end
  end

  defp same?(nil, nil), do: true
  defp same?(nil, _), do: false
  defp same?(_, nil), do: false
  defp same?(a, b), do: a.values == b.values and notes(a) == notes(b)

  defp notes(row), do: Map.take(row, [:owner, :until, :change, :forced])

  defp count?(:scalar, _row), do: true
  # A time budget (`wall`, and `wall:<tier>` and `median:<path>` of a
  # `time.ceiling`, testing/FR-1102) merges as a ceiling, never as a count.
  defp count?(:keyed, row),
    do: row.key != "wall" and not String.starts_with?(row.key, ["wall:", "median:"])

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
      else: %{higher | values: values, line: line(kind, higher.key, values, higher)}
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

    notes = Map.merge(notes(theirs), notes(ours), fn _key, other, mine -> mine || other end)

    cond do
      values == ours.values and notes == notes(ours) ->
        ours

      values == theirs.values and notes == notes(theirs) ->
        theirs

      true ->
        row = Map.merge(%{ours | values: values}, notes)
        %{row | line: line(kind, ours.key, values, row)}
    end
  end

  defp line(kind, key, values, row) do
    body =
      case kind do
        :surface -> Enum.join([key | values], " ")
        :bytes -> Enum.join([key | values], " ")
        :keyed -> Enum.join([key | values], " ")
        :prose -> Enum.join([key | values], "|")
        :scalar -> Enum.join(values)
      end

    body <> annotation(row)
  end

  defp annotation(row) do
    case for key <- [:owner, :until, :change, :forced], value = row[key], do: "#{key}: #{value}" do
      [] -> ""
      notes -> "  # " <> Enum.join(notes, " ")
    end
  end

  defp conflict({ours, theirs}, marker, path, hints) do
    [String.duplicate("<", marker) <> " ours"] ++
      line_of(ours) ++
      [String.duplicate("=", marker)] ++
      line_of(theirs) ++
      [String.duplicate(">", marker) <> " theirs; re-measure: #{remeasure(path, hints)}"]
  end

  defp remeasure(path, hints),
    do: hints[path] || hints[Path.basename(path)] || "the tool that writes #{path}"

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
    dir =
      Path.join(
        System.tmp_dir!(),
        "bookkeeping-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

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
