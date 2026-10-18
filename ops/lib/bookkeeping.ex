defmodule Ops.Bookkeeping do
  @moduledoc """
  Ceilings and baselines as rows keyed by what they measure: parsing,
  rendering, the raises between two versions of a file
  (`verification/FR-042`) and the three-way merge git runs as the
  `bookkeeping` merge driver (`verification/FR-050`).

  Not compiled into any application: the commit-msg hook and the merge
  driver run it under plain `elixir`, so every reader loads this file with
  `Code.require_file/2`.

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

  A data row may end in `# change: <id>`, naming the open OpenSpec change
  that explains its raise.
  """

  @surface_fields ~w(lines comments socket attrs)
  @registers ~w(ops/baselines/pipeline_stages.tsv)
  @annotation ~r/\s+#\s*change:\s*(\S+)\s*$/
  @integer ~r/\A-?\d+\z/
  @commit_mark "\x1dcommit "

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
  @type raise :: {String.t(), String.t(), String.t() | nil, String.t()}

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

  @doc "Whether a change on both sides of a merge is settled by taking the lower value."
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

  @doc "The name of field `index` of a row in a file of `kind`."
  def field(:surface, index), do: Enum.at(@surface_fields, index, "field#{index}")
  def field(_kind, _index), do: "value"

  @doc """
  Every raise from `base` to `head`, two documents of one file, as
  `{key, field, from, to}`. A row new in `head` is a raise of its whole row
  (`field` `"row"`, `from` `nil`); a row gone, a lowered value and a register
  are not raises.
  """
  @spec raises(doc(), doc()) :: [raise()]
  def raises(%{kind: :register}, %{kind: :register}), do: []

  def raises(%{kind: kind} = base, head) do
    before = rows(base)
    after_ = rows(head)
    gone = before |> Map.drop(Map.keys(after_)) |> Enum.group_by(&stem(elem(&1, 0)))

    after_
    |> Enum.sort()
    |> Enum.flat_map_reduce(gone, fn {key, row}, gone ->
      case {Map.fetch(before, key), Map.get(gone, stem(key), [])} do
        {{:ok, was}, _} ->
          {raised_fields(kind, key, was.values, row.values), gone}

        {:error, [{_, was} | rest]} ->
          {raised_fields(kind, key, was.values, row.values), Map.put(gone, stem(key), rest)}

        {:error, []} ->
          {[{key, "row", nil, Enum.join(row.values, " ")}], gone}
      end
    end)
    |> elem(0)
  end

  defp stem(key), do: String.replace(key, ~r/#\d+\z/, "")

  defp raised_fields(kind, key, was, now) do
    for {{from, to}, index} <- Enum.with_index(Enum.zip(was, now)),
        higher?(to, from),
        do: {key, field(kind, index), from, to}
  end

  defp higher?(to, from) do
    case {number(to), number(from)} do
      {nil, _} -> false
      {_, nil} -> from == "-" and to != "-"
      {a, b} -> a > b
    end
  end

  @doc "A field's value as a number, or `nil` for `-` and anything else."
  def number(value) do
    case Float.parse(value) do
      {number, ""} -> number
      _ -> nil
    end
  end

  @doc """
  Whether the raise of `key` in `path` is explained: a `Ratchet-Raise:
  <path> <key> -- <reason>` trailer among `trailers` names it, or `row`
  carries a `# change: <id>` annotation naming one of `open_changes`.
  """
  def explained?(path, key, row, trailers, open_changes) do
    annotated? = row != nil and row.change != nil and row.change in open_changes
    annotated? or Enum.any?(trailers, &(trailer(&1) == {path, words(key)}))
  end

  @doc "A `Ratchet-Raise:` trailer's value as `{path, key words}`, or `nil`."
  def trailer(value) do
    value = value |> String.replace_prefix("Ratchet-Raise:", "") |> String.trim()

    case String.split(value, ~r/\s+--(?:\s+|\z)/, parts: 2) do
      [named, _reason] ->
        case String.split(named, ~r/\s+/, parts: 2, trim: true) do
          [path] -> {path, ""}
          [path, key] -> {path, words(key)}
          [] -> nil
        end

      _ ->
        nil
    end
  end

  defp words(key), do: key |> String.split(~r/\s+/, trim: true) |> Enum.join(" ")

  @doc "The trailer that explains the raise of `key` in `path`."
  def trailer_for(path, key),
    do: String.trim("Ratchet-Raise: #{path} #{words(key)}") <> " -- <reason>"

  @doc """
  The raises in a unified diff of bookkeeping files, as `{path, raise, row}`
  where `row` is the raised row as the diff leaves it (`nil` for a scalar
  lowered to nothing). Only the removed and added lines are compared, so a
  row's whole text must sit on one line, as it does in every kind.
  """
  @spec diff_raises(String.t()) :: [{String.t(), raise(), row() | nil}]
  def diff_raises(diff) do
    for {path, minus, plus} <- diff_files(diff),
        kind(path) != nil,
        base = parse(path, Enum.join(minus, "\n")),
        head = parse(path, Enum.join(plus, "\n")),
        {key, _, _, _} = raise <- raises(base, head),
        do: {path, raise, Map.get(rows(head), key)}
  end

  defp diff_files(diff) do
    diff
    |> String.split(~r/^diff --git /m, trim: true)
    |> Enum.flat_map(fn section ->
      [first | lines] = String.split(section, "\n")

      case Regex.run(~r{ b/(\S+)$}, first) do
        [_, path] -> [{path, hunk_lines(lines, "-"), hunk_lines(lines, "+")}]
        nil -> []
      end
    end)
  end

  defp hunk_lines(lines, sign) do
    lines
    |> Enum.drop_while(&(not String.starts_with?(&1, "@@")))
    |> Enum.filter(&String.starts_with?(&1, sign))
    |> Enum.map(&String.replace_prefix(&1, sign, ""))
  end

  @doc """
  The raises in `raises` (from `diff_raises/1`) that neither a trailer in
  `trailers` nor a row annotation naming one of `open_changes` explains.
  A trailer naming a file and no key explains every raise in that file.
  """
  def unexplained(raises, trailers, open_changes) do
    Enum.reject(raises, fn {path, {key, _, _, _}, row} ->
      explained?(path, key, row, trailers, open_changes) or
        Enum.any?(trailers, &(trailer(&1) == {path, ""}))
    end)
  end

  @doc "One unexplained raise as a sentence and the trailer that explains it."
  def describe({path, {key, "row", nil, to}, _row}),
    do: "#{path}: new row #{inspect(key)} (#{to}); add `#{trailer_for(path, key)}`"

  def describe({path, {key, field, from, to}, _row}) do
    named = if key == "", do: field, else: "#{inspect(key)} #{field}"
    "#{path}: #{named} #{from} -> #{to}; add `#{trailer_for(path, key)}`"
  end

  @doc "The OpenSpec changes open in the checkout at `root`."
  def open_changes(root) do
    dir = Path.join(root, "openspec/changes")

    case File.ls(dir) do
      {:ok, names} -> Enum.filter(names, &(&1 != "archive" and File.dir?(Path.join(dir, &1))))
      {:error, _} -> []
    end
  end

  @doc """
  The unexplained raises staged in the repository at `root` for a commit
  whose message is in `message_file`.
  """
  def staged(root, message_file) do
    diff = git!(root, ["diff", "--cached" | diff_flags()] ++ ["--" | pathspecs()])
    trailers = message_trailers(root, message_file)
    unexplained(diff_raises(diff), trailers, open_changes(root))
  end

  defp message_trailers(root, message_file) do
    root
    |> git!(["interpret-trailers", "--parse", message_file])
    |> String.split("\n", trim: true)
    |> Enum.filter(&String.starts_with?(&1, "Ratchet-Raise:"))
  end

  @doc """
  Every commit in `range` (not merges) of the repository at `root` with the
  raises it made, as `{sha, subject, raises, trailers}`.
  """
  def commits(root, range_args) do
    format =
      "--format=#{@commit_mark}%H%x1f%s%x1f%(trailers:key=Ratchet-Raise,valueonly,separator=%x1e)"

    root
    |> git!(["log", "--no-merges", format | diff_flags()] ++ range_args ++ ["--" | pathspecs()])
    |> String.split(@commit_mark, trim: true)
    |> Enum.map(fn entry ->
      [head | patch] = String.split(entry, "\n", parts: 2)
      [sha, subject, trailers] = String.split(head, "\x1f")
      trailers = trailers |> String.split("\x1e", trim: true) |> Enum.map(&String.trim/1)
      {sha, subject, diff_raises(Enum.join(patch)), trailers}
    end)
  end

  @doc """
  The commits on the branch since its merge-base with `base` that raised a
  row with no reason a check reads, as `{sha, subject, unexplained}`. Only
  commits made after `ops/scripts/ratchet_raises.exs` was added are held to
  the rule; an annotation may name an open or an archived change.
  """
  def branch(root, base) do
    with {fork, 0} <- System.cmd("git", ["merge-base", base, "HEAD"], cd: root),
         [rule | _] <- rule_commits(root) do
      changes = open_changes(root) ++ archived_changes(root)
      range = ["--ancestry-path", "#{rule}..HEAD", "^#{String.trim(fork)}"]

      for {sha, subject, raises, trailers} <- commits(root, range),
          missing = unexplained(raises, trailers, changes),
          missing != [],
          do: {sha, subject, missing}
    else
      _ -> []
    end
  end

  defp rule_commits(root) do
    root
    |> git!(~w(log --diff-filter=A --format=%H -- ops/scripts/ratchet_raises.exs))
    |> String.split("\n", trim: true)
    |> Enum.reverse()
  end

  defp archived_changes(root) do
    case File.ls(Path.join(root, "openspec/changes/archive")) do
      {:ok, names} -> Enum.map(names, &String.replace(&1, ~r/\A\d{4}-\d{2}-\d{2}-/, ""))
      {:error, _} -> []
    end
  end

  @doc "The number of commits since `since` that raised each bookkeeping file."
  def raising_commits(root, since) do
    for {_sha, _subject, raises, _} <- commits(root, ["--since=#{since}"]),
        path <- raises |> Enum.map(&elem(&1, 0)) |> Enum.uniq(),
        reduce: %{} do
      counts -> Map.update(counts, path, 1, &(&1 + 1))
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
  takes that side; on both sides, a ceiling takes the lower value of each
  field and a baseline conflicts. Comment lines changed on both sides keep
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
      kind in [:surface, :bytes, :prose, :keyed, :scalar] -> lower(kind, ours, theirs)
      true -> {:conflict, {ours, theirs}}
    end
  end

  defp same?(nil, nil), do: true
  defp same?(nil, _), do: false
  defp same?(_, nil), do: false
  defp same?(a, b), do: a.values == b.values and a.change == b.change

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
      "ratchet_raises.tsv" -> "the count `mix openspec.check` prints"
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

  defp diff_flags,
    do: ~w(-p -U0 --no-color --no-ext-diff --no-renames --src-prefix=a/ --dst-prefix=b/)

  defp git!(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> out
      {out, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end
end
