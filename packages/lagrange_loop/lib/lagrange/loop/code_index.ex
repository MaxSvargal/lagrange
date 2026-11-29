defmodule Lagrange.Loop.CodeIndex do
  @moduledoc """
  The code index behind `mix lagrange.where` (`coding-loop/FR-1874`). It
  records, for every tracked `.ex` and `.exs` file of a checkout: the modules
  it defines with their lines, its public functions with arity and line, the
  modules and `Module.function` calls it names (aliases resolved), and the
  requirement ids it cites. Contract files add the test path each scenario
  names. A module's callers and covering tests are derived from those facts.

  The index is one file (JSON text, named .term for the approved design) under the checkout's `_build/`, never in git.
  `build/2` re-reads only the files whose size or mtime changed, so a rebuild
  after a landing costs a `git ls-files` and a stat per file.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Git

  @version 1
  @file_name "lagrange_code_index.term"
  @limit 12
  @id ~r{\b[a-z][a-z-]*/FR-\d+(?:/S\d+)?}
  @module_ref ~r/\b[A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*/
  @call_ref ~r/\b([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*)\.([a-z_][A-Za-z0-9_]*[?!]?)/
  @defmodule ~r/^\s*defmodule\s+([A-Z][A-Za-z0-9_.]*)\s+do/
  @def ~r/^\s*def(macro)?\s+([a-z_][A-Za-z0-9_]*[?!]?)(\(|\s|,|$)/
  @alias ~r/^\s*alias\s+([A-Z][A-Za-z0-9_]*(?:\.[A-Z][A-Za-z0-9_]*)*)(?:\.\{([^}]*)\})?(?:\s*,\s*as:\s*([A-Z][A-Za-z0-9_]*))?/

  @type entry :: %{
          key: {integer(), non_neg_integer()},
          modules: [{String.t(), pos_integer()}],
          funs: [{String.t(), String.t(), non_neg_integer(), pos_integer()}],
          refs: [String.t()],
          calls: [String.t()],
          ids: [String.t()]
        }
  @type t :: %{
          version: pos_integer(),
          files: %{String.t() => entry()},
          scenarios: %{String.t() => [String.t()]}
        }

  @doc "The path of the index file of the checkout `root`."
  @spec path(Path.t()) :: Path.t()
  def path(root), do: Path.join([root, "_build", @file_name])

  @doc """
  Brings the stored index of `root` up to date and returns it: files that are
  unchanged by size and mtime keep their entry, the rest are parsed again,
  deleted files drop out. `:files` (a list of relative paths) replaces
  `git ls-files`.
  """
  @spec build(Path.t(), keyword()) :: t()
  def build(root, opts \\ []) do
    old = load(root)

    files =
      for rel <- Keyword.get_lazy(opts, :files, fn -> tracked(root) end),
          Regex.match?(~r/\.exs?\z/, rel),
          stat = stat(root, rel),
          into: %{} do
        case old.files[rel] do
          %{key: ^stat} = kept -> {rel, kept}
          _ -> {rel, parse(File.read!(Path.join(root, rel)), stat)}
        end
      end

    index = %{version: @version, files: files, scenarios: scenarios(root, opts)}
    if index != old, do: store(root, index)
    index
  end

  @doc "Parses one file's text into its entry (the facts above)."
  @spec parse(String.t(), {integer(), non_neg_integer()}) :: entry()
  def parse(text, key) do
    lines = text |> String.split("\n") |> Enum.with_index(1)
    aliases = aliases(lines)
    resolve = fn name -> resolve(name, aliases) end

    {modules, funs, _} =
      Enum.reduce(lines, {[], [], nil}, fn {line, n}, {mods, funs, current} ->
        case {Regex.run(@defmodule, line), current && Regex.run(@def, line)} do
          {[_, mod], _} ->
            name = nested(current, mod)
            {[{name, n} | mods], funs, name}

          {nil, [_, _, fun, _]} ->
            {mods, [{current, fun, arity(line), n} | funs], current}

          _ ->
            {mods, funs, current}
        end
      end)

    %{
      key: key,
      modules: Enum.reverse(modules),
      funs: funs |> Enum.reverse() |> Enum.uniq_by(fn {m, f, a, _} -> {m, f, a} end),
      refs: @module_ref |> Regex.scan(text) |> Enum.map(fn [r] -> resolve.(r) end) |> Enum.uniq(),
      calls:
        @call_ref
        |> Regex.scan(text)
        |> Enum.map(fn [_, m, f] -> resolve.(m) <> "." <> f end)
        |> Enum.uniq(),
      ids: @id |> Regex.scan(text) |> Enum.map(&hd/1) |> Enum.uniq()
    }
  end

  @doc """
  Answers `query` from `index` in at most about 40 lines: a requirement or
  scenario id, `Module`, `Module.function[/arity]`, a file path or a bare
  function name.
  """
  @spec where(t(), String.t()) :: String.t()
  def where(index, query) do
    query = String.trim(query)

    lines =
      cond do
        query == "" ->
          ["usage: mix lagrange.where MODULE | Module.function | PATH | FR-ID | function"]

        Regex.match?(~r{\A[a-z][a-z-]*/FR-\d+(/S\d+)?\z}, query) ->
          by_id(index, query)

        Regex.match?(~r{\A[a-z][a-z0-9_]*/.+|\.exs?\z}, query) ->
          by_path(index, query)

        Regex.match?(~r/\A[A-Z]/, query) ->
          by_module_or_function(index, query)

        true ->
          by_function_name(index, query)
      end

    Enum.join(lines, "\n")
  end

  defp by_module_or_function(index, query) do
    case defined(index, query) do
      [] ->
        case Regex.run(~r/\A(.+)\.([a-z_][A-Za-z0-9_]*[?!]?)(?:\/(\d+))?\z/, query) do
          [_, mod, fun | arity] -> by_function(index, mod, fun, arity)
          nil -> ["no module, function, file or id matches #{query}"]
        end

      defs ->
        Enum.flat_map(defs, fn {mod, file, line} -> module_lines(index, mod, file, line) end)
    end
  end

  defp module_lines(index, mod, file, line) do
    funs = for {_, {^mod, f, a, l}} <- all_funs(index), do: {f, a, l}

    ["#{mod}  #{file}:#{line}"] ++
      section(
        "public functions",
        Enum.map(Enum.sort(funs), fn {f, a, l} -> "  #{f}/#{a}  :#{l}" end)
      ) ++
      section("callers", Enum.map(callers(index, mod, file), &"  #{&1}")) ++
      section("tests", Enum.map(tests(index, mod), &"  #{&1}"))
  end

  defp by_function(index, mod, fun, arity) do
    wanted = if arity == [], do: nil, else: String.to_integer(hd(arity))

    defs =
      for {file, {^mod, ^fun, a, l}} <- all_funs(index),
          wanted in [nil, a],
          do: "#{file}:#{l}  #{mod}.#{fun}/#{a}"

    case defs do
      [] ->
        ["no public function #{mod}.#{fun} in the index"]

      _ ->
        who =
          for {file, e} <- Enum.sort(index.files), "#{mod}.#{fun}" in e.calls, do: "  #{file}"

        Enum.sort(defs) ++ section("callers", who)
    end
  end

  defp by_function_name(index, name) do
    defs =
      for {file, {m, ^name, a, l}} <- all_funs(index), do: "#{file}:#{l}  #{m}.#{name}/#{a}"

    if defs == [], do: ["no function named #{name} in the index"], else: bound(Enum.sort(defs))
  end

  defp by_id(index, id) do
    cited = for {file, e} <- Enum.sort(index.files), id in e.ids, do: "  #{file}"
    contract = Enum.map(Map.get(index.scenarios, id, []), &"  #{&1}")

    ["#{id}"] ++ section("contract tests", contract) ++ section("files citing it", cited)
  end

  defp by_path(index, path) do
    case index.files[path] do
      nil ->
        ["no indexed file #{path}"]

      e ->
        mods = Enum.map(e.modules, fn {m, l} -> "  #{m}  :#{l}" end)
        defined = MapSet.new(e.modules, &elem(&1, 0))

        used =
          if String.ends_with?(path, "_test.exs"),
            do: for(r <- e.refs, defined_in?(index, r), r not in defined, do: "  #{r}"),
            else: []

        ["#{path}"] ++
          section("modules", mods) ++
          section("covers", used) ++
          section(
            "tests",
            Enum.flat_map(e.modules, fn {m, _} -> Enum.map(tests(index, m), &"  #{&1}") end)
          )
    end
  end

  defp defined_in?(index, mod), do: defined(index, mod) != []

  defp defined(index, mod) do
    for {file, e} <- Enum.sort(index.files), {^mod, line} <- e.modules, do: {mod, file, line}
  end

  defp all_funs(index) do
    for {file, e} <- Enum.sort(index.files), f <- e.funs, do: {file, f}
  end

  defp callers(index, mod, own) do
    for {file, e} <- Enum.sort(index.files), file != own, mod in e.refs, not test?(file), do: file
  end

  defp tests(index, mod) do
    for {file, e} <- Enum.sort(index.files), test?(file), mod in e.refs, do: file
  end

  defp test?(file), do: String.ends_with?(file, "_test.exs")

  defp section(_title, []), do: []

  defp section(title, rows) do
    ["#{title} (#{length(rows)}):"] ++ bound(rows)
  end

  defp bound(rows) when length(rows) <= @limit, do: rows
  defp bound(rows), do: Enum.take(rows, @limit) ++ ["  ... #{length(rows) - @limit} more"]

  defp nested(nil, name), do: name

  defp nested(current, name),
    do: if(String.contains?(name, "."), do: name, else: current <> "." <> name)

  # `def name(a, b \\ 1)` defines two arities; the index keeps the highest.
  defp arity(line) do
    case Regex.run(~r/^\s*def(?:macro)?\s+[a-z_][A-Za-z0-9_]*[?!]?\((.*)$/, line) do
      nil -> 0
      [_, rest] -> rest |> args_text() |> count_args()
    end
  end

  defp args_text(rest), do: take_balanced(String.graphemes(rest), 1, [])

  defp take_balanced([], _depth, acc), do: acc |> Enum.reverse() |> Enum.join()
  defp take_balanced([")" | _], 1, acc), do: take_balanced([], 0, acc)

  defp take_balanced([c | rest], depth, acc) when c in ["(", "[", "{"],
    do: take_balanced(rest, depth + 1, [c | acc])

  defp take_balanced([c | rest], depth, acc) when c in [")", "]", "}"],
    do: take_balanced(rest, depth - 1, [c | acc])

  defp take_balanced([c | rest], depth, acc), do: take_balanced(rest, depth, [c | acc])

  defp count_args(text) do
    if String.trim(text) == "" do
      0
    else
      {n, _} =
        text
        |> String.graphemes()
        |> Enum.reduce({1, 0}, fn
          c, {n, d} when c in ["(", "[", "{"] -> {n, d + 1}
          c, {n, d} when c in [")", "]", "}"] -> {n, d - 1}
          ",", {n, 0} -> {n + 1, 0}
          _, acc -> acc
        end)

      n
    end
  end

  defp aliases(lines) do
    Enum.reduce(lines, %{}, fn {line, _}, acc ->
      case Regex.run(@alias, line) do
        nil -> acc
        [_, full] -> Map.put(acc, last(full), full)
        [_, full, ""] -> Map.put(acc, last(full), full)
        [_, full, group] -> group_aliases(acc, full, group)
        [_, full, "", as] -> Map.put(acc, as, full)
        [_, full, _group, as] -> Map.put(acc, as, full)
      end
    end)
  end

  defp group_aliases(acc, base, group) do
    group
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce(acc, fn name, acc -> Map.put(acc, last(name), base <> "." <> name) end)
  end

  defp last(name), do: name |> String.split(".") |> List.last()

  defp resolve(name, aliases) do
    [head | rest] = String.split(name, ".")

    case aliases do
      %{^head => full} -> Enum.join([full | rest], ".")
      _ -> name
    end
  end

  defp tracked(root) do
    root
    |> Git.run!(["ls-files", "-z", "--cached", "--others", "--exclude-standard"], trim: false)
    |> String.split("\0", trim: true)
  end

  defp stat(root, rel) do
    case File.stat(Path.join(root, rel), time: :posix) do
      {:ok, %File.Stat{type: :regular, mtime: m, size: s}} -> {m, s}
      _ -> nil
    end
  end

  # Scenario id -> the test files its contract names (`app:` puts them under
  # `packages/APP/`). Contracts are read on every build: a few hundred small files.
  defp scenarios(root, opts) do
    contracts =
      Keyword.get_lazy(opts, :contracts, fn ->
        root
        |> Git.run!(
          [
            "ls-files",
            "-z",
            "--",
            "openspec/changes/*/contract.yaml",
            "openspec/specs/*/contract.yaml"
          ],
          trim: false
        )
        |> String.split("\0", trim: true)
      end)

    contracts
    |> Enum.flat_map(fn rel ->
      case File.read(Path.join(root, rel)) do
        {:ok, text} -> contract_rows(text)
        _ -> []
      end
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {id, paths} -> {id, paths |> Enum.uniq() |> Enum.sort()} end)
  end

  @doc false
  @spec contract_rows(String.t()) :: [{String.t(), String.t()}]
  def contract_rows(text) do
    text
    |> String.split(~r/^\s*- id:\s*/m)
    |> tl()
    |> Enum.flat_map(fn block ->
      [id | rest] = String.split(block, "\n")
      body = Enum.join(rest, "\n")

      case Regex.run(~r/^\s*test:\s*(\S+)/m, body) do
        nil ->
          []

        [_, test] ->
          app = Regex.run(~r/^\s*app:\s*(\S+)/m, body)

          [
            {String.trim(id),
             if(app, do: Path.join(["packages", Enum.at(app, 1), test]), else: test)}
          ]
      end
    end)
  end

  defp load(root) do
    with {:ok, bin} <- File.read(path(root)),
         {:ok, %{"version" => @version, "files" => files, "scenarios" => scenarios}}
         when is_map(files) and is_map(scenarios) <- JSON.decode(bin),
         {:ok, files} <- decode_files(files),
         {:ok, scenarios} <- decode_scenarios(scenarios) do
      %{version: @version, files: files, scenarios: scenarios}
    else
      _ -> %{version: @version, files: %{}, scenarios: %{}}
    end
  end

  # Nothing read from disk is trusted: a file that does not have exactly the
  # shape `store/2` writes is dropped and the index is rebuilt.
  defp decode_files(files) do
    Enum.reduce_while(files, {:ok, %{}}, fn {rel, raw}, {:ok, acc} ->
      case decode_entry(raw) do
        {:ok, entry} -> {:cont, {:ok, Map.put(acc, rel, entry)}}
        _ -> {:halt, :error}
      end
    end)
  end

  defp decode_entry(%{
         "key" => [size, mtime],
         "modules" => modules,
         "funs" => funs,
         "refs" => refs,
         "calls" => calls,
         "ids" => ids
       })
       when is_integer(size) and is_integer(mtime) and mtime >= 0 do
    with {:ok, modules} <- tuples(modules, [&is_binary/1, &pos?/1]),
         {:ok, funs} <- tuples(funs, [&is_binary/1, &is_binary/1, &nonneg?/1, &pos?/1]),
         true <- strings?(refs) and strings?(calls) and strings?(ids) do
      {:ok,
       %{key: {size, mtime}, modules: modules, funs: funs, refs: refs, calls: calls, ids: ids}}
    else
      _ -> :error
    end
  end

  defp decode_entry(_), do: :error

  defp decode_scenarios(scenarios) do
    if Enum.all?(scenarios, fn {_id, paths} -> strings?(paths) end),
      do: {:ok, scenarios},
      else: :error
  end

  defp tuples(rows, checks) when is_list(rows) do
    if Enum.all?(rows, &row?(&1, checks)),
      do: {:ok, Enum.map(rows, &List.to_tuple/1)},
      else: :error
  end

  defp tuples(_, _), do: :error

  defp row?(row, checks) when is_list(row) and length(row) == length(checks),
    do: row |> Enum.zip(checks) |> Enum.all?(fn {v, check} -> check.(v) end)

  defp row?(_, _), do: false

  defp pos?(v), do: is_integer(v) and v > 0
  defp nonneg?(v), do: is_integer(v) and v >= 0
  defp strings?(list), do: is_list(list) and Enum.all?(list, &is_binary/1)

  defp encode(index) do
    files =
      Map.new(index.files, fn {rel, e} ->
        {rel,
         %{
           "key" => Tuple.to_list(e.key),
           "modules" => Enum.map(e.modules, &Tuple.to_list/1),
           "funs" => Enum.map(e.funs, &Tuple.to_list/1),
           "refs" => e.refs,
           "calls" => e.calls,
           "ids" => e.ids
         }}
      end)

    JSON.encode!(%{"version" => index.version, "files" => files, "scenarios" => index.scenarios})
  end

  defp store(root, index) do
    File.mkdir_p!(Path.dirname(path(root)))
    tmp = path(root) <> ".tmp#{System.unique_integer([:positive])}"
    File.write!(tmp, encode(index))
    File.rename!(tmp, path(root))
  end
end
