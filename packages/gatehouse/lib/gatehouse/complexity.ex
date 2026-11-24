defmodule Gatehouse.Complexity do
  @moduledoc """
  Each package's complexity against the rows of its `complexity.ceiling`
  (`testing/FR-299`): modules over 400 lines, functions over 40 lines
  (heredoc lines excluded), moduledocs over 15 lines, application config
  keys and environment variables read, and behaviours with one
  implementation and no test double, all under `lib`. A measure above its
  row is reported with the files it counts; it never blocks. A run whose
  diff touches files (`Gatehouse.Touched`) reports a package only when the
  diff touches it, naming only the counted files the diff touched
  (`verification/FR-1092`).

  The `complexity:` section of `.gatehouse.exs`: `packages:`, the glob of
  package directories (default `packages/*`); `declarations:` (default
  `[]`), modules whose `use` makes a `lib` module a declaration, adds rows of
  `lib` and `test` lines per declaration (`testing/FR-1015`).
  """
  @behaviour Gatehouse.Check

  alias Gatehouse.{Bookkeeping, Config, Finding, SourceCache, Touched}

  @file_name "complexity.ceiling"
  @settings [packages: "packages/*", declarations: []]
  @limits %{module: 400, function: 40, moduledoc: 15}
  @rows ~w(modules_over_400 functions_over_40 moduledocs_over_15 config_keys env_vars single_impl_behaviours)
  @declaration_rows ~w(lines_per_declaration test_lines_per_declaration)
  @defs [:def, :defp, :defmacro, :defmacrop]
  @env_reads [:get_env, :fetch_env, :fetch_env!, :compile_env, :compile_env!]
  @mocks [:Mox, :Hammox]

  defp settings(root),
    do: :complexity |> Config.section(root) |> Keyword.validate!(@settings)

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root), do: findings(root, Touched.files(root))

  @doc false
  @spec findings(Path.t(), Touched.t()) :: [Finding.t()]
  def findings(root, touched) do
    for {dir, measures} <- measure(root),
        Touched.under?(touched, [dir]),
        ceilings = ceilings(Path.join(root, dir)),
        row <- @rows ++ @declaration_rows,
        {count, all} <- [Map.get(measures, row)],
        count > Map.get(ceilings, row, 0),
        named = touched_names(all, touched),
        named != [] do
      %Finding{
        rule: "complexity",
        file: Path.join(dir, @file_name),
        message:
          "#{row} #{count} > #{Map.get(ceilings, row, "no row")}: #{Enum.join(named, ", ")}"
      }
    end
  end

  # The counted names a diff touched: a name led by a path counts when the
  # diff touches that path; one with no path (a config key, a behaviour)
  # counts with its package.
  defp touched_names(named, :all), do: named

  defp touched_names(named, touched) do
    Enum.filter(named, fn name ->
      case Regex.run(~r/\A([^\s:]+\.exs?)[\s:]/, name) do
        [_, path] -> MapSet.member?(touched, path)
        nil -> true
      end
    end)
  end

  @doc """
  Writes each package's `complexity.ceiling`: a row more than two bands
  of its `bookkeeping: [ratchets:]` entry above its measure is lowered to
  the measure plus one band (`verification/FR-1090`), a missing row
  the package measured is added at the measure plus one band, and no row
  is raised.
  """
  @spec write(Path.t()) :: [Path.t()]
  def write(root), do: write_rows(root, measure(root))

  @doc "`write/1` for the package directory `dir` alone (`verification/FR-1146`)."
  @spec write(Path.t(), String.t()) :: {:ok, [Path.t()]} | {:error, String.t()}
  def write(root, dir) do
    dir = Path.relative_to(Path.expand(dir, root), root)

    case List.keyfind(measure(root), dir, 0) do
      nil ->
        {:error,
         "#{dir} is not a package directory under `#{settings(root)[:packages]}` with a lib"}

      package ->
        {:ok, write_rows(root, [package])}
    end
  end

  defp write_rows(root, packages) do
    settings = Bookkeeping.settings(root)

    for {dir, measures} <- packages,
        path = Path.join([root, dir, @file_name]),
        text = if(File.regular?(path), do: File.read!(path), else: ""),
        entry = Bookkeeping.ratchet(Path.join(dir, @file_name), settings) || [],
        written = lower(text, measures, Bookkeeping.band(entry)),
        written != text do
      File.write!(path, written)
      Path.join(dir, @file_name)
    end
  end

  defp lower(text, measures, band) do
    lines = text |> String.trim_trailing("\n") |> String.split("\n") |> Enum.reject(&(&1 == ""))

    kept =
      Enum.map(lines, fn line ->
        with %{key: key} = row <- row(line),
             {count, _} <- Map.get(measures, key) do
          Bookkeeping.lower_line(:keyed, row, count, band)
        else
          _ -> line
        end
      end)

    held = for line <- lines, %{key: key} <- [row(line)], into: MapSet.new(), do: key

    added =
      for row <- @rows ++ @declaration_rows,
          {count, _} <- [measures[row]],
          row not in held,
          do: "#{row} #{count + Bookkeeping.band_width(band, count)}"

    Enum.join(kept ++ added, "\n") <> "\n"
  end

  defp row(line) do
    trimmed = String.trim(line)

    if trimmed == "" or String.starts_with?(trimmed, "#"),
      do: nil,
      else: Bookkeeping.row(:keyed, line)
  end

  defp ceilings(dir) do
    case File.read(Path.join(dir, @file_name)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            %{key: key, values: [n | _]} <- [row(line)],
            {count, ""} <- [Integer.parse(n)],
            into: %{},
            do: {key, count}

      {:error, _} ->
        %{}
    end
  end

  @doc "Each package directory under `root`, relative to it, with `%{row => {count, names}}`."
  @spec measure(Path.t()) :: [{String.t(), %{String.t() => {non_neg_integer(), [String.t()]}}}]
  def measure(root) do
    SourceCache.memoized(fn _memo ->
      dirs =
        for dir <- root |> Path.join(settings(root)[:packages]) |> Path.wildcard() |> Enum.sort(),
            File.dir?(Path.join(dir, "lib")),
            do: Path.relative_to(dir, root)

      scans = Map.new(dirs, &{&1, scan_tree(root, &1)})
      impls = implementations(scans)
      declared = Enum.map(settings(root)[:declarations], &inspect/1)
      result = Enum.map(dirs, &{&1, measures(scans[&1], impls, declared)})
      SourceCache.save()
      result
    end)
  end

  defp scan_tree(root, dir) do
    files = fn glob ->
      for path <- root |> Path.join(dir) |> Path.join(glob) |> Path.wildcard() |> Enum.sort(),
          do: {Path.relative_to(path, root), scan(path)}
    end

    %{lib: files.("lib/**/*.ex"), test: files.("test/**/*.{ex,exs}")}
  end

  defp measures(%{lib: lib, test: test}, impls, declared) do
    facts = fn key -> for {path, scan} <- lib, fact <- scan[key], do: {path, fact} end

    modules =
      for {path, {name, lines}} <- facts.(:modules),
          lines > @limits.module,
          do: "#{path} #{name} #{lines}"

    functions =
      for {path, {name, line, lines}} <- facts.(:functions),
          lines > @limits.function,
          do: "#{path}:#{line} #{name} #{lines}"

    docs =
      for {path, {name, lines}} <- facts.(:moduledocs),
          lines > @limits.moduledoc,
          do: "#{path} #{name} #{lines}"

    behaviours =
      for {_path, behaviour} <- facts.(:behaviours),
          impls |> Map.get(behaviour, %{lib: 0, test: 0}) |> Kernel.==(%{lib: 1, test: 0}),
          do: behaviour

    %{
      "modules_over_400" => counted(modules),
      "functions_over_40" => counted(functions),
      "moduledocs_over_15" => counted(docs),
      "config_keys" => counted(facts.(:config_keys) |> Enum.map(&elem(&1, 1)) |> Enum.uniq()),
      "env_vars" => counted(facts.(:env_vars) |> Enum.map(&elem(&1, 1)) |> Enum.uniq()),
      "single_impl_behaviours" => counted(Enum.uniq(behaviours))
    }
    |> Map.merge(per_declaration(lib, test, declared))
  end

  # `testing/FR-1015`, `testing/FR-1016`: a declaration is a `lib` module
  # that `use`s a module named in `declarations:`.
  defp per_declaration(_lib, _test, []), do: %{}

  defp per_declaration(lib, test, declared) do
    modules =
      for {_path, scan} <- lib,
          {module, target} <- scan.uses,
          target in declared,
          uniq: true,
          do: module

    case length(modules) do
      0 ->
        %{}

      n ->
        lines = fn files -> Enum.sum(for {_path, scan} <- files, do: scan.lines) end
        ratio = fn total -> {div(total, n), ["lines #{total}", "declarations #{n}"]} end

        %{
          "lines_per_declaration" => ratio.(lines.(lib)),
          "test_lines_per_declaration" => ratio.(lines.(test))
        }
    end
  end

  defp counted(names), do: {length(names), Enum.sort(names)}

  defp implementations(scans) do
    for {_dir, %{lib: lib, test: test}} <- scans,
        {where, files} <- [lib: lib, test: test],
        {_path, scan} <- files,
        behaviour <- scan.implements,
        reduce: %{} do
      acc ->
        acc
        |> Map.put_new(behaviour, %{lib: 0, test: 0})
        |> update_in([behaviour, where], &(&1 + 1))
    end
  end

  defp scan(path), do: SourceCache.fetch(__MODULE__, :scan, path, &scan_source/1)

  defp scan_source(source) do
    empty = %{
      modules: [],
      functions: [],
      moduledocs: [],
      config_keys: [],
      env_vars: [],
      behaviours: [],
      implements: [],
      uses: [],
      lines: non_blank(source)
    }

    case Code.string_to_quoted(source,
           token_metadata: true,
           literal_encoder: &{:ok, {:__block__, &2, [&1]}},
           emit_warnings: false
         ) do
      {:ok, ast} ->
        heredocs = heredoc_lines(ast)
        aliases = aliases(ast)
        facts = walk(ast, [], aliases, heredocs, empty)
        facts = %{facts | uses: uses(ast, [], aliases, [])}

        Map.new(facts, fn
          {key, list} when is_list(list) -> {key, Enum.reverse(list)}
          pair -> pair
        end)

      {:error, _} ->
        empty
    end
  end

  defp walk({:defmodule, meta, [name, [{_do, body}]]}, scope, aliases, heredocs, facts) do
    module = scope ++ alias_parts(name)
    label = Enum.join(module, ".")
    facts = add(facts, :modules, {label, span(meta, body, MapSet.new())})
    walk(body, module, aliases, heredocs, facts)
  end

  defp walk({kind, meta, [head | _] = args} = node, scope, aliases, heredocs, facts)
       when kind in @defs do
    facts =
      case function_name(head) do
        nil ->
          facts

        name ->
          add(
            facts,
            :functions,
            {"#{Enum.join(scope, ".")}.#{name}", meta[:line], span(meta, node, heredocs)}
          )
      end

    walk(args, scope, aliases, heredocs, facts)
  end

  defp walk({:@, _, [{:moduledoc, _, [doc]}]}, scope, _aliases, _heredocs, facts) do
    case literal(doc) do
      text when is_binary(text) ->
        add(facts, :moduledocs, {Enum.join(scope, "."), text |> String.trim() |> line_count()})

      _ ->
        facts
    end
  end

  defp walk({:@, _, [{attr, _, _}]}, scope, _aliases, _heredocs, facts)
       when attr in [:callback, :macrocallback] do
    behaviour = Enum.join(scope, ".")
    if behaviour in facts.behaviours, do: facts, else: add(facts, :behaviours, behaviour)
  end

  defp walk({:@, _, [{:behaviour, _, [name]}]}, scope, aliases, _heredocs, facts) do
    case module_name(name, scope, aliases) do
      nil -> facts
      behaviour -> add(facts, :implements, behaviour)
    end
  end

  defp walk({:|>, _, [left, {call, meta, args}]}, scope, aliases, heredocs, facts)
       when is_list(args),
       do: walk({call, meta, [left | args]}, scope, aliases, heredocs, facts)

  defp walk(
         {{:., _, [{:__aliases__, _, [:Application]}, fun]}, _, [app, key | _]} = node,
         scope,
         aliases,
         heredocs,
         facts
       )
       when fun in @env_reads do
    facts =
      case config_key(key) do
        nil -> facts
        key -> add(facts, :config_keys, "#{render(app)}.#{key}")
      end

    walk_children(node, scope, aliases, heredocs, facts)
  end

  defp walk(
         {{:., _, [{:__aliases__, _, [:System]}, fun]}, _, [name | _]} = node,
         scope,
         aliases,
         heredocs,
         facts
       )
       when fun in [:get_env, :fetch_env, :fetch_env!] do
    facts =
      case literal(name) do
        var when is_binary(var) -> add(facts, :env_vars, var)
        _ -> facts
      end

    walk_children(node, scope, aliases, heredocs, facts)
  end

  defp walk(
         {{:., _, [{:__aliases__, _, [mock]}, :defmock]}, _, [_name, opts]} = node,
         scope,
         aliases,
         heredocs,
         facts
       )
       when mock in @mocks do
    facts =
      with opts when is_list(opts) <- literal(opts),
           {_, target} <- Enum.find(opts, fn {key, _} -> literal(key) == :for end),
           behaviour when behaviour != nil <- module_name(target, scope, aliases) do
        add(facts, :implements, behaviour)
      else
        _ -> facts
      end

    walk_children(node, scope, aliases, heredocs, facts)
  end

  defp walk(node, scope, aliases, heredocs, facts),
    do: walk_children(node, scope, aliases, heredocs, facts)

  defp walk_children({form, _, args}, scope, aliases, heredocs, facts) when is_list(args),
    do: walk([form | args], scope, aliases, heredocs, facts)

  defp walk_children({left, right}, scope, aliases, heredocs, facts),
    do: walk([left, right], scope, aliases, heredocs, facts)

  defp walk_children(list, scope, aliases, heredocs, facts) when is_list(list),
    do: Enum.reduce(list, facts, &walk(&1, scope, aliases, heredocs, &2))

  defp walk_children(_leaf, _scope, _aliases, _heredocs, facts), do: facts

  defp non_blank(source),
    do: source |> String.split("\n") |> Enum.count(&(String.trim(&1) != ""))

  # Each `{module, used module}` outside a `quote` block.
  defp uses({:defmodule, _, [name, [{_do, body}]]}, scope, aliases, acc),
    do: uses(body, scope ++ alias_parts(name), aliases, acc)

  defp uses({:quote, _, _}, _scope, _aliases, acc), do: acc

  defp uses({:use, _, [target | _]}, scope, aliases, acc) when scope != [] do
    case module_name(target, scope, aliases) do
      nil -> acc
      used -> [{Enum.join(scope, "."), used} | acc]
    end
  end

  defp uses({form, _, args}, scope, aliases, acc) when is_list(args),
    do: uses([form | args], scope, aliases, acc)

  defp uses({left, right}, scope, aliases, acc), do: uses([left, right], scope, aliases, acc)

  defp uses(list, scope, aliases, acc) when is_list(list),
    do: Enum.reduce(list, acc, &uses(&1, scope, aliases, &2))

  defp uses(_leaf, _scope, _aliases, acc), do: acc

  defp add(facts, key, fact), do: Map.update!(facts, key, &[fact | &1])

  defp span(meta, node, heredocs) do
    first = meta[:line]
    last = max(last_line(node, first), get_in(meta, [:end, :line]) || first)
    last - first + 1 - Enum.count(heredocs, &(&1 > first and &1 <= last))
  end

  defp last_line(node, acc) do
    node
    |> Macro.prewalk(acc, fn
      {_, meta, _} = n, acc when is_list(meta) ->
        lines = [meta[:line], get_in(meta, [:end, :line]), get_in(meta, [:closing, :line])]
        {n, Enum.max([acc | Enum.filter(lines, &is_integer/1)])}

      n, acc ->
        {n, acc}
    end)
    |> elem(1)
  end

  defp heredoc_lines(ast) do
    ast
    |> Macro.prewalk(MapSet.new(), fn
      {_, meta, args} = node, acc when is_list(meta) and is_list(args) ->
        if meta[:delimiter] in [~s("""), "'''"] do
          first = meta[:line]
          last = first + newlines(args) + 1
          {node, Enum.into((first + 1)..last//1, acc)}
        else
          {node, acc}
        end

      node, acc ->
        {node, acc}
    end)
    |> elem(1)
  end

  defp newlines(args) do
    args
    |> Macro.prewalk(0, fn
      text, acc when is_binary(text) -> {text, acc + line_count(text) - 1}
      node, acc -> {node, acc}
    end)
    |> elem(1)
  end

  defp line_count(text), do: text |> String.split("\n") |> length()

  defp function_name({:when, _, [head | _]}), do: function_name(head)

  defp function_name({name, _, args}) when is_atom(name) and name not in [:__block__, :unquote],
    do: "#{name}/#{if is_list(args), do: length(args), else: 0}"

  defp function_name(_head), do: nil

  defp config_key(key) do
    case literal(key) do
      key when is_atom(key) -> key
      [first | _] -> literal(first)
      _ -> nil
    end
  end

  defp literal({:__block__, _, [value]}), do: literal(value)

  defp literal({sigil, _, [{:<<>>, _, [text]}, _]}) when is_atom(sigil) and is_binary(text),
    do: text

  defp literal(list) when is_list(list), do: Enum.map(list, &literal_pair/1)
  defp literal(value) when is_atom(value) or is_binary(value), do: value
  defp literal(_other), do: nil

  defp literal_pair({key, value}), do: {literal(key), value}
  defp literal_pair(other), do: literal(other)

  defp render(node) do
    node
    |> Macro.prewalk(fn
      {:__block__, _, [value]} when not is_tuple(value) or tuple_size(value) != 3 -> value
      other -> other
    end)
    |> Macro.to_string()
  end

  defp aliases(ast) do
    ast
    |> Macro.prewalk(%{}, fn
      {:alias, _, [{:__aliases__, _, parts} | rest]} = node, acc ->
        as =
          with [opts] <- rest,
               opts when is_list(opts) <- literal(opts),
               {_, {:__aliases__, _, [as]}} <- Enum.find(opts, &(literal(elem(&1, 0)) == :as)) do
            as
          else
            _ -> List.last(parts)
          end

        {node, if(Enum.all?(parts, &is_atom/1), do: Map.put(acc, as, parts), else: acc)}

      {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]} = node, acc ->
        acc =
          for {:__aliases__, _, parts} <- children,
              Enum.all?(base ++ parts, &is_atom/1),
              into: acc,
              do: {List.last(parts), base ++ parts}

        {node, acc}

      node, acc ->
        {node, acc}
    end)
    |> elem(1)
  end

  defp module_name({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, scope, _aliases)
       when scope != [],
       do: Enum.join(scope ++ rest, ".")

  defp module_name({:__aliases__, _, [first | rest] = parts}, _scope, aliases)
       when is_atom(first) do
    case Map.fetch(aliases, first) do
      {:ok, full} -> Enum.join(full ++ rest, ".")
      :error -> Enum.join(parts, ".")
    end
  end

  defp module_name(other, _scope, _aliases) do
    case literal(other) do
      atom when is_atom(atom) and atom != nil ->
        atom |> Atom.to_string() |> String.trim_leading("Elixir.")

      _ ->
        nil
    end
  end

  defp alias_parts({:__aliases__, _, parts}),
    do: Enum.map(parts, fn part -> if is_atom(part), do: Atom.to_string(part), else: "?" end)

  defp alias_parts(other), do: [render(other)]
end
