defmodule Gatehouse.Tests.RetiredHelpers do
  @moduledoc """
  A product's retired test helpers only fall (`testing/FR-1838`). Each entry
  of `tests: [retired_helpers: [{key, matcher, replacement}]]` whose
  `<key> <count>` row in `retired_helpers.ceiling` is not commented out is
  counted over the test files outside `test/support`. A matcher is
  `{:call, name}`, `{:call, Alias, name}`, either with `first: atom` (the
  first literal atom among the arguments), `{:defp, name}`, `{:use, Alias}`
  or a `Regex`, read line by line.

  A count over its row, a changed test file holding more calls than the
  same file on the base and a row above the base's without `# change:` are
  findings; a row above the count is reported with the value to write.
  """
  @moduledoc tier: :internal
  @behaviour Gatehouse.Check

  alias Gatehouse.Base

  @file_name "retired_helpers.ceiling"
  @defs [:def, :defp, :defmacro, :defmacrop]

  @type matcher ::
          {:call, atom()}
          | {:call, atom(), atom() | keyword()}
          | {:call, module(), atom(), keyword()}
          | {:defp, atom()}
          | {:use, module()}
          | Regex.t()

  @impl Gatehouse.Check
  def findings(root) do
    for f <- found(root, []),
        do: %Gatehouse.Finding{
          rule: "retired_helpers",
          file: f.file,
          line: f.line,
          message: f.detail,
          advisory: Map.get(f, :report, false)
        }
  end

  @doc """
  The findings over `dir` in `Gatehouse.Tests.SuiteChecks`' shape. `opts`:
  `base:` (`Gatehouse.Base.ref/1`).
  """
  @spec found(Path.t(), keyword()) :: [Gatehouse.Tests.SuiteChecks.finding()]
  def found(dir, opts) do
    case entries(dir) do
      [] -> []
      entries -> found(dir, entries, Keyword.get_lazy(opts, :base, fn -> Base.ref(dir) end))
    end
  end

  defp found(dir, entries, base) do
    rows = dir |> Path.join(@file_name) |> File.read() |> rows()
    active = for {key, _, _} = entry <- entries, Map.has_key?(rows, key), do: entry

    hits =
      for file <- test_files(dir),
          source = File.read!(Path.join(dir, file)),
          {key, matcher, _} <- active,
          line <- lines(source, matcher),
          do: {key, file, line}

    counts = Enum.frequencies_by(hits, &elem(&1, 0))
    changes = with {:ok, changes} <- Base.changes(dir, base), do: changes, else: (_ -> [])

    gained(dir, base, changes, active) ++
      over(active, rows, counts) ++
      raised(dir, base, changes, rows) ++ lower(active, rows, counts)
  end

  defp entries(dir), do: Keyword.get(Gatehouse.Config.section(:tests, dir), :retired_helpers, [])

  @doc "`retired_helpers.ceiling`'s active rows as `%{key => %{count, change}}`."
  @spec rows({:ok, String.t()} | {:error, term()} | :error) :: map()
  def rows({:ok, text}) do
    for line <- String.split(text, "\n"),
        line = String.trim(line),
        line != "" and not String.starts_with?(line, "#"),
        [key, n | _] <- [String.split(line)],
        {count, ""} <- [Integer.parse(n)],
        into: %{},
        do: {key, %{count: count, change: Regex.match?(~r/#\s*change:\s*\S/, line)}}
  end

  def rows(_missing), do: %{}

  defp gained(dir, base, changes, active) do
    for {kind, file} <- changes,
        kind in [:added, :modified] and test_file?(file),
        source = File.read!(Path.join(dir, file)),
        {key, matcher, replacement} <- active,
        now = lines(source, matcher),
        was = base_lines(dir, base, file, matcher),
        line <- now |> Enum.take(-max(length(now) - was, 0)) |> Enum.reverse(),
        do: %{file: file, line: line, detail: "calls #{key}; use #{replacement}"}
  end

  defp base_lines(dir, base, file, matcher) do
    case Base.show(dir, base, file) do
      {:ok, text} -> length(lines(text, matcher))
      :error -> 0
    end
  end

  defp over(active, rows, counts) do
    for {key, _, replacement} <- active,
        count = Map.get(counts, key, 0),
        row = rows[key].count,
        count > row,
        do: %{
          file: @file_name,
          line: nil,
          detail: "#{key}: #{count} calls > row #{row} in #{@file_name}; use #{replacement}"
        }
  end

  defp raised(dir, base, changes, rows) do
    was = if {:modified, @file_name} in changes, do: rows(Base.show(dir, base, @file_name))

    for {key, row} <- Enum.sort(rows),
        old = was[key],
        old != nil and row.count > old.count and not row.change,
        do: %{
          file: @file_name,
          line: nil,
          detail: "#{key}: row raised from #{old.count} to #{row.count} without # change:"
        }
  end

  defp lower(active, rows, counts) do
    for {key, _, _} <- active,
        count = Map.get(counts, key, 0),
        count < rows[key].count,
        do: %{
          file: @file_name,
          line: nil,
          report: true,
          detail: "#{key}: lower the row to #{count}"
        }
  end

  defp test_files(dir) do
    dir
    |> Path.join("test/**/*.{ex,exs}")
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, dir))
    |> Enum.filter(&test_file?/1)
    |> Enum.sort()
  end

  defp test_file?(rel),
    do:
      String.starts_with?(rel, "test/") and not String.starts_with?(rel, "test/support/") and
        Path.extname(rel) in ~w(.ex .exs)

  @doc "The lines of `source` where `matcher` matches, in order; a heredoc or a comment holds none."
  @spec lines(String.t(), matcher()) :: [pos_integer()]
  def lines(source, %Regex{} = regex) do
    for {text, n} <- Enum.with_index(String.split(source, "\n"), 1),
        Regex.match?(regex, text),
        do: n
  end

  def lines(source, matcher) do
    matcher = normalize(matcher)

    case Code.string_to_quoted(source, columns: true) do
      {:ok, ast} -> ast |> Macro.prewalk([], &hit(&1, &2, matcher)) |> elem(1) |> Enum.sort()
      {:error, _} -> lines(source, fallback(matcher))
    end
  end

  defp normalize({:call, name}), do: {:call, nil, name, nil}
  defp normalize({:call, name, opts}) when is_list(opts), do: {:call, nil, name, opts[:first]}
  defp normalize({:call, alias, name}), do: {:call, parts(alias), name, nil}
  defp normalize({:call, alias, name, opts}), do: {:call, parts(alias), name, opts[:first]}
  defp normalize({:defp, name}), do: {:defp, name}
  defp normalize({:use, alias}), do: {:use, parts(alias)}

  defp parts(alias), do: Module.split(alias)

  defp hit({kind, meta, [head | rest]}, acc, matcher) when kind in @defs do
    acc = if defp?(kind, head, matcher), do: [meta[:line] | acc], else: acc
    {{kind, meta, rest}, acc}
  end

  defp hit({:use, meta, [{:__aliases__, _, written} | _]} = node, acc, {:use, parts}),
    do: {node, if(suffix?(parts, written), do: [meta[:line] | acc], else: acc)}

  defp hit({{:., _, [{:__aliases__, _, written}, name]}, meta, args} = node, acc, matcher)
       when is_list(args) do
    case matcher do
      {:call, parts, ^name, first} ->
        ok? = (parts == nil or suffix?(parts, written)) and first?(args, first)
        {node, if(ok?, do: [meta[:line] | acc], else: acc)}

      _other ->
        {node, acc}
    end
  end

  defp hit({name, meta, args} = node, acc, {:call, _parts, name, first}) when is_list(args),
    do: {node, if(first?(args, first), do: [meta[:line] | acc], else: acc)}

  defp hit(node, acc, _matcher), do: {node, acc}

  defp defp?(:defp, {:when, _, [head | _]}, matcher), do: defp?(:defp, head, matcher)
  defp defp?(:defp, {name, _, _}, {:defp, name}), do: true
  defp defp?(_kind, _head, _matcher), do: false

  defp first?(_args, nil), do: true
  defp first?(args, first), do: Enum.find(args, &is_atom/1) == first

  defp suffix?(parts, written) do
    Enum.all?(written, &is_atom/1) and length(written) <= length(parts) and
      Enum.take(parts, -length(written)) == Enum.map(written, &Atom.to_string/1)
  end

  defp fallback({:call, _parts, name, _first}), do: word(Atom.to_string(name))
  defp fallback({:defp, name}), do: ~r/^\s*defp\s+#{Regex.escape(Atom.to_string(name))}(?![\w?!])/
  defp fallback({:use, parts}), do: ~r/^\s*use\s+(?:[\w.]+\.)?#{Regex.escape(List.last(parts))}\b/

  defp word(name), do: ~r/(?<![\w.])#{Regex.escape(name)}(?![\w?!])/
end
