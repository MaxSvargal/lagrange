defmodule Ops.PackageSurface do
  @moduledoc """
  A package's surface against its consumers (`platform/FR-040`), behaviour
  held as data (`platform/FR-041`), `Application` env read outside the
  package's Config module (`platform/FR-042`), and the test kit's declared
  surface (`testing/FR-055`).

  Reads source with `Code.string_to_quoted/2`, never compiled code, so it
  grades an uncompiled directory. Not compiled into any application:
  `Ops.Gates`, the root `mix package_surface` alias and the contract graders
  load it with `Code.require_file/2`.

  `<package>/surface.baseline` holds `unused <Module>.<name>/<arity>`,
  `option <name>`, `data <file> <form>` and `env <file> <count>` rows;
  `<package>/options.ceiling` holds `options <n>`. Both only shrink.
  """

  @root Path.expand("../..", __DIR__)
  @baseline "surface.baseline"
  @ceiling "options.ceiling"
  @evaluators [:eval_string, :eval_quoted, :eval_file]
  @env_reads [:get_env, :fetch_env, :fetch_env!, :get_all_env, :compile_env, :compile_env!]
  @data_names [:rule, :rules, :expression, :condition, :script, :steps, :workflow]
  @data_types [:string, :map, :term]
  @dsl_structs [[:Spark, :Dsl, :Entity], [:Spark, :Dsl, :Section]]

  @type mfa_row :: {module(), atom(), non_neg_integer()}

  @doc "The repository root."
  def root, do: @root

  @doc "Each package directory under `repo_root`: `packages/*` with a `mix.exs`."
  def packages(repo_root \\ @root) do
    repo_root
    |> Path.join("packages/*/mix.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.dirname/1)
    |> Enum.sort()
  end

  @doc "The consumer roots of `package`: every app and every other package and sdk under `repo_root`."
  def consumer_roots(package, repo_root \\ @root) do
    apps = Path.wildcard(Path.join(repo_root, "apps/*/{lib,test,dev}"))

    others =
      for dir <- Path.wildcard(Path.join(repo_root, "{packages,sdk}/*/{lib,test,dev}")),
          Path.dirname(dir) != Path.expand(package),
          do: dir

    Enum.sort(apps ++ others)
  end

  # -- exports ---------------------------------------------------------------

  @doc "The exports under `<package_root>/lib` no file under `consumer_roots` calls."
  @spec unused(Path.t(), [Path.t()]) :: [mfa_row()]
  def unused(package_root, consumer_roots),
    do: unused_in(package_root, uses(consumer_roots, package_root))

  defp unused_in(package_root, uses) do
    for {module, name, min, max} <- exports(package_root),
        not Enum.any?(min..max//1, &called?(uses, module, name, &1)),
        do: {module, name, max}
  end

  defp called?(uses, module, name, arity),
    do: MapSet.member?(uses.calls, {module, name, arity})

  @doc "Every public function under `<package_root>/lib` as `{module, name, min_arity, max_arity}`, less `@impl` and `@doc false` ones."
  def exports(package_root) do
    package_root
    |> lib_files()
    |> Enum.flat_map(fn path -> path |> parse() |> module_defs([]) end)
    |> Enum.group_by(fn {module, name, min, max, _hidden?} -> {module, name, min, max} end)
    |> Enum.reject(fn {_key, defs} -> Enum.any?(defs, &elem(&1, 4)) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  defp module_defs({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] do
    if Enum.all?(parts, &is_atom/1),
      do: body_defs(body, Module.concat(prefix ++ parts), prefix ++ parts),
      else: []
  end

  defp module_defs({:quote, _, _}, _prefix), do: []
  defp module_defs({:defimpl, _, _}, _prefix), do: []
  defp module_defs({_, _, args}, prefix) when is_list(args), do: module_defs(args, prefix)
  defp module_defs({left, right}, prefix), do: module_defs([left, right], prefix)

  defp module_defs(list, prefix) when is_list(list),
    do: Enum.flat_map(list, &module_defs(&1, prefix))

  defp module_defs(_leaf, _prefix), do: []

  defp body_defs({:__block__, _, statements}, module, parts) do
    {defs, _pending} =
      Enum.flat_map_reduce(statements, false, fn statement, hidden? ->
        statement_defs(statement, module, parts, hidden?)
      end)

    defs
  end

  defp body_defs(statement, module, parts),
    do: statement |> statement_defs(module, parts, false) |> elem(0)

  defp statement_defs({:@, _, [{:impl, _, [value]}]}, _module, _parts, _hidden?),
    do: {[], value != false}

  defp statement_defs({:@, _, [{:doc, _, [false]}]}, _module, _parts, _hidden?), do: {[], true}

  defp statement_defs({:@, _, [{:doc, _, _}]}, _module, _parts, hidden?), do: {[], hidden?}

  defp statement_defs({definer, _, [head | _]}, module, _parts, hidden?)
       when definer in [:def, :defdelegate] do
    case signature(head) do
      {name, min, max} -> {[{module, name, min, max, hidden?}], false}
      nil -> {[], false}
    end
  end

  defp statement_defs({definer, _, _}, _module, _parts, _hidden?)
       when definer in [:defp, :defmacro, :defmacrop, :defguard, :defguardp],
       do: {[], false}

  defp statement_defs({definer, _, _} = nested, _module, parts, hidden?)
       when definer in [:defmodule, :defprotocol],
       do: {module_defs(nested, parts), hidden?}

  defp statement_defs({:quote, _, _}, _module, _parts, hidden?), do: {[], hidden?}
  defp statement_defs({:defimpl, _, _}, _module, _parts, hidden?), do: {[], hidden?}

  defp statement_defs({:__block__, _, _} = block, module, parts, hidden?),
    do: {body_defs(block, module, parts), hidden?}

  defp statement_defs({_, _, args}, module, parts, hidden?) when is_list(args),
    do: {nested_defs(args, module, parts), hidden?}

  defp statement_defs(_other, _module, _parts, hidden?), do: {[], hidden?}

  defp nested_defs(args, module, parts) do
    Enum.flat_map(args, fn
      [{:do, _} | _] = blocks ->
        Enum.flat_map(blocks, fn {_, body} -> body_defs(body, module, parts) end)

      {_, _, _} = node ->
        node |> statement_defs(module, parts, false) |> elem(0)

      _ ->
        []
    end)
  end

  defp signature({:when, _, [head | _]}), do: signature(head)

  defp signature({name, _, args}) when is_atom(name) and name not in [:unquote, :__aliases__] do
    args = if is_list(args), do: args, else: []
    defaults = Enum.count(args, &match?({:\\, _, _}, &1))
    {name, length(args) - defaults, length(args)}
  end

  defp signature(_head), do: nil

  # -- options ---------------------------------------------------------------

  @doc "The option names in the `schema:` of each `Spark.Dsl.Entity` and `Spark.Dsl.Section` under `<package_root>/lib`."
  @spec options(Path.t()) :: [atom()]
  def options(package_root) do
    package_root
    |> option_entries()
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "The options no file under `consumer_roots` sets, as a call or a keyword key."
  @spec unused_options(Path.t(), [Path.t()]) :: [atom()]
  def unused_options(package_root, consumer_roots),
    do: unused_options_in(package_root, uses(consumer_roots, package_root))

  defp unused_options_in(package_root, uses),
    do: Enum.reject(options(package_root), &MapSet.member?(uses.names, &1))

  defp option_entries(package_root) do
    for path <- lib_files(package_root),
        ast = parse(path),
        attributes = attributes(ast),
        aliases = aliases(ast),
        {schema, line} <- dsl_schemas(ast, aliases),
        {name, opts} <- schema_entries(schema, attributes),
        do: {name, Keyword.get(opts, :type), relative(path, package_root), line}
  end

  defp dsl_schemas(ast, aliases) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:%, meta, [{:__aliases__, _, parts}, {:%{}, _, fields}]} = node, acc ->
          if resolve(parts, aliases) in @dsl_structs and Keyword.keyword?(fields) and
               Keyword.has_key?(fields, :schema),
             do: {node, [{Keyword.fetch!(fields, :schema), meta[:line]} | acc]},
             else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp schema_entries({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: attributes |> Map.get(name, []) |> schema_entries(attributes)

  defp schema_entries({:++, _, [left, right]}, attributes),
    do: schema_entries(left, attributes) ++ schema_entries(right, attributes)

  defp schema_entries(list, _attributes) when is_list(list) do
    for {name, opts} <- list,
        is_atom(name),
        do: {name, if(Keyword.keyword?(opts), do: opts, else: [])}
  end

  defp schema_entries(_other, _attributes), do: []

  defp attributes(ast) do
    {_, found} =
      Macro.prewalk(ast, %{}, fn
        {:@, _, [{name, _, [value]}]} = node, acc when is_atom(name) ->
          {node, Map.put_new(acc, name, value)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  # -- logic as data ---------------------------------------------------------

  @doc "Each evaluator call and each rule-like option or attribute held as data under `<package_root>/lib`, as `{file, line, form}`."
  @spec logic_as_data(Path.t()) :: [{String.t(), pos_integer(), String.t()}]
  def logic_as_data(package_root) do
    calls =
      for path <- lib_files(package_root),
          {line, form} <- evaluators(parse(path)),
          do: {relative(path, package_root), line, form}

    attributes =
      for path <- lib_files(package_root),
          {line, name} <- data_attributes(parse(path)),
          do: {relative(path, package_root), line, "attribute #{name}"}

    options =
      for {name, type, file, line} <- option_entries(package_root),
          name in @data_names and data_type?(type),
          do: {file, line, "option #{name}"}

    Enum.sort(calls ++ attributes ++ options)
  end

  defp evaluators(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Code]}, fun]}, meta, _} = node, acc
        when fun in @evaluators ->
          {node, [{meta[:line], "Code.#{fun}"} | acc]}

        {{:., _, [:erl_eval, fun]}, meta, _} = node, acc ->
          {node, [{meta[:line], ":erl_eval.#{fun}"} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp data_attributes(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {:attribute, meta, [name, type | _]} = node, acc when name in @data_names ->
          if data_type?(type), do: {node, [{meta[:line], name} | acc]}, else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp data_type?(type) when type in @data_types, do: true

  defp data_type?({wrapper, inner}) when wrapper in [:array, :list, :wrap_list],
    do: data_type?(inner)

  defp data_type?([inner]), do: data_type?(inner)
  defp data_type?(_type), do: false

  # -- environment -----------------------------------------------------------

  @doc "Each `Application` env read under `<package_root>/lib` outside the file defining `<Root>.Config`, as `{file, line}`."
  @spec env_reads(Path.t()) :: [{String.t(), pos_integer()}]
  def env_reads(package_root) do
    config = Module.concat(root_parts(package_root) ++ [:Config])

    for path <- lib_files(package_root),
        ast = parse(path),
        config not in defined(ast, []),
        line <- env_lines(ast),
        do: {relative(path, package_root), line}
  end

  defp env_lines(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [:Application]}, fun]}, meta, _} = node, acc
        when fun in @env_reads ->
          {node, [meta[:line] | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.sort(found)
  end

  defp root_parts(package_root) do
    mix = Path.join(package_root, "mix.exs")

    app =
      with {:ok, text} <- File.read(mix),
           [_, app] <- Regex.run(~r/\bapp:\s*:(\w+)/, text) do
        app
      else
        _ -> Path.basename(package_root)
      end

    app |> String.split("_", parts: 2) |> Enum.map(&(&1 |> Macro.camelize() |> String.to_atom()))
  end

  defp defined({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] do
    if Enum.all?(parts, &is_atom/1),
      do: [Module.concat(prefix ++ parts) | defined(body, prefix ++ parts)],
      else: defined(body, prefix)
  end

  defp defined({left, _, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined({left, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined(list, prefix) when is_list(list), do: Enum.flat_map(list, &defined(&1, prefix))
  defp defined(_leaf, _prefix), do: []

  # -- consumers -------------------------------------------------------------

  @doc """
  What the files under `consumer_roots` use: `calls`, remote calls and
  captures as `{module, name, arity}` with aliases resolved within the file,
  and local calls to an imported or used module; `names`, every local call
  name and keyword key. Files under `<exclude>/lib` and `<exclude>/test` are
  not read.
  """
  def uses(consumer_roots, exclude \\ nil) do
    files = consumer_files(consumer_roots, exclude)
    merge_uses(files, by_file(files))
  end

  defp consumer_files(consumer_roots, exclude) do
    own =
      if exclude,
        do: Enum.map(~w(lib test), &(Path.join(Path.expand(exclude), &1) <> "/")),
        else: []

    consumer_roots
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "**/*.{ex,exs}")))
    |> Enum.map(&Path.expand/1)
    |> Enum.uniq()
    |> Enum.reject(fn path -> Enum.any?(own, &String.starts_with?(path, &1)) end)
  end

  defp by_file(files) do
    files
    |> Task.async_stream(&{&1, file_uses(&1)}, ordered: false, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  defp merge_uses(files, by_file) do
    Enum.reduce(files, %{calls: MapSet.new(), names: MapSet.new()}, fn path, acc ->
      uses = Map.fetch!(by_file, path)
      %{calls: MapSet.union(acc.calls, uses.calls), names: MapSet.union(acc.names, uses.names)}
    end)
  end

  defp file_uses(path) do
    ast = parse(path)
    aliases = aliases(ast)
    imports = imports(ast, aliases)
    {_, acc} = Macro.prewalk(ast, %{calls: [], names: []}, &collect(&1, &2, aliases, imports))
    %{calls: MapSet.new(acc.calls), names: MapSet.new(acc.names)}
  end

  defp collect(
         {:&, _, [{:/, _, [{{:., _, [{:__aliases__, _, parts}, fun]}, _, []}, arity]}]},
         acc,
         aliases,
         _imports
       )
       when is_atom(fun) and is_integer(arity) do
    {:ok, add_call(acc, {resolve_module(parts, aliases), fun, arity})}
  end

  defp collect(
         {:|>, meta, [left, {{:., _, [{:__aliases__, _, parts}, fun]}, call_meta, args}]},
         acc,
         aliases,
         _imports
       )
       when is_atom(fun) and is_list(args) do
    acc = add_call(acc, {resolve_module(parts, aliases), fun, length(args) + 1})
    {{:|>, meta, [left, {:__block__, call_meta, args}]}, acc}
  end

  defp collect({:|>, meta, [left, {fun, call_meta, args}]}, acc, _aliases, imports)
       when is_atom(fun) and is_list(args) and fun not in [:__aliases__, :., :__block__] do
    acc = add_local(acc, fun, length(args) + 1, imports)
    {{:|>, meta, [left, {:__block__, call_meta, args}]}, acc}
  end

  defp collect({{:., _, [{:__aliases__, _, parts}, fun]}, _, args} = node, acc, aliases, _imports)
       when is_atom(fun) and is_list(args) do
    {node, add_call(acc, {resolve_module(parts, aliases), fun, length(args)})}
  end

  defp collect({fun, _, args} = node, acc, _aliases, imports)
       when is_atom(fun) and is_list(args) do
    {node, add_local(acc, fun, length(args), imports)}
  end

  defp collect(list, acc, _aliases, _imports) when is_list(list) do
    keys = for {key, _} <- list, is_atom(key), do: key
    {list, %{acc | names: keys ++ acc.names}}
  end

  defp collect(node, acc, _aliases, _imports), do: {node, acc}

  defp add_call(acc, call), do: %{acc | calls: [call | acc.calls]}

  defp add_local(acc, fun, arity, imports) do
    calls = for module <- imports, do: {module, fun, arity}
    %{acc | calls: calls ++ acc.calls, names: [fun | acc.names]}
  end

  defp imports(ast, aliases) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {kind, _, [{:__aliases__, _, parts} | _]} = node, acc when kind in [:import, :use] ->
          {node, [resolve_module(parts, aliases) | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(found)
  end

  defp aliases(ast) do
    {_, found} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes} | _]} = node, acc ->
          acc =
            for {:__aliases__, _, parts} <- suffixes,
                Enum.all?(base ++ parts, &is_atom/1),
                reduce: acc do
              acc -> Map.put(acc, List.last(parts), base ++ parts)
            end

          {node, acc}

        {:alias, _, [{:__aliases__, _, parts}, opts]} = node, acc when is_list(opts) ->
          case Keyword.get(opts, :as) do
            {:__aliases__, _, [as]} when is_atom(as) -> {node, put_alias(acc, as, parts)}
            _ -> {node, put_alias(acc, List.last(parts), parts)}
          end

        {:alias, _, [{:__aliases__, _, parts}]} = node, acc ->
          {node, put_alias(acc, List.last(parts), parts)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp put_alias(acc, as, parts) do
    if is_atom(as) and Enum.all?(parts, &is_atom/1), do: Map.put(acc, as, parts), else: acc
  end

  defp resolve([head | rest] = parts, aliases) when is_atom(head) do
    case Map.fetch(aliases, head) do
      {:ok, full} -> full ++ rest
      :error -> parts
    end
  end

  defp resolve(parts, _aliases), do: parts

  defp resolve_module(parts, aliases) do
    resolved = resolve(parts, aliases)
    if Enum.all?(resolved, &is_atom/1), do: Module.concat(resolved), else: nil
  end

  # -- the check -------------------------------------------------------------

  @doc """
  `:ok`, printing as reported findings every unused export or option, data
  form and env read `<package_root>/surface.baseline` does not hold, and an
  option count over `<package_root>/options.ceiling`.
  """
  def check(package_root, consumer_roots),
    do: check_with(package_root, uses(consumer_roots, package_root))

  defp check_with(package_root, uses) do
    case problems(package_root, uses) do
      [] ->
        :ok

      problems ->
        Mix.shell().info("""
        reported: package_surface: #{relative(package_root, @root)}:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: call it from a consumer, make it `defp`, `@doc false` or `@impl`, or delete it;
        move an env read into the package's Config module.
        """)

        :ok
    end
  end

  defp problems(package_root, uses) do
    allowed = package_root |> Path.join(@baseline) |> read_baseline()
    measured = measure(package_root, uses)

    rows =
      for row <- measured.rows, row not in allowed.rows, do: "not in #{@baseline}: #{row}"

    env =
      for {file, count} <- measured.env,
          count > Map.get(allowed.env, file, 0),
          do:
            "#{@baseline}: #{file} reads Application env #{count} times, allowed #{Map.get(allowed.env, file, 0)}"

    ceiling = package_root |> Path.join(@ceiling) |> read_ceiling()

    over =
      if measured.options > ceiling,
        do: ["#{@ceiling}: #{measured.options} options > #{ceiling}"],
        else: []

    rows ++ env ++ over
  end

  defp measure(package_root, uses) do
    unused =
      for {module, name, arity} <- unused_in(package_root, uses),
          uniq: true,
          do: "unused #{inspect(module)}.#{name}/#{arity}"

    options = for name <- unused_options_in(package_root, uses), do: "option #{name}"

    data =
      for {file, _line, form} <- logic_as_data(package_root),
          uniq: true,
          do: "data #{file} #{form}"

    env = package_root |> env_reads() |> Enum.frequencies_by(&elem(&1, 0))

    %{rows: unused ++ options ++ data, env: env, options: length(options(package_root))}
  end

  defp read_baseline(path) do
    lines =
      case File.read(path) do
        {:ok, text} -> text |> String.split("\n") |> Enum.map(&String.trim/1)
        {:error, _} -> []
      end

    lines = Enum.reject(lines, &(&1 == "" or String.starts_with?(&1, "#")))

    env =
      for "env " <> rest <- lines,
          [file, count] <- [String.split(rest)],
          into: %{},
          do: {file, String.to_integer(count)}

    %{rows: lines |> Enum.reject(&String.starts_with?(&1, "env ")) |> MapSet.new(), env: env}
  end

  defp read_ceiling(path) do
    with {:ok, text} <- File.read(path),
         [_, count] <- Regex.run(~r/^options\s+(\d+)/m, text) do
      String.to_integer(count)
    else
      _ -> 0
    end
  end

  @doc "`surface.baseline` and `options.ceiling` of `package_root` at its current state."
  def render(package_root, uses) do
    measured = measure(package_root, uses)

    env =
      for {file, count} <- Enum.sort(measured.env), do: "env #{file} #{count}"

    baseline =
      "# Surface rows of this package (platform/FR-040, FR-041, FR-042); they only shrink.\n" <>
        Enum.map_join(Enum.sort(measured.rows) ++ env, "", &(&1 <> "\n"))

    {baseline, "options #{measured.options}\n"}
  end

  # -- the test kit ----------------------------------------------------------

  @kit_dir "sdk/axonn_test_kit"
  @practices_doc "docs/agents/testing-practices.md"
  @readme_start "<!-- surface:start -->"
  @readme_end "<!-- surface:end -->"
  @kit_call ~r/\b(AxonnTestKit(?:\.[A-Z]\w*)*)\.([a-z_]\w*[!?]?)/
  @kit_use ~r/\buse\s+(AxonnTestKit(?:\.[A-Z]\w*)+)/
  @any_kit_call ~r/\b((?:[A-Z]\w*\.)*\w*TestKit(?:\.[A-Z]\w*)*)(?:\.([a-z_]\w*[!?]?))?/

  @doc """
  The findings of the test kit's surface check (`testing/FR-055`), each
  `%{file, line, message}`. Options: `root:`, `kit:` (the package),
  `hygiene:` (the file of `AxonnGen.TestHygiene` rows, `nil` to skip),
  `practices:` (the page whose `{#anchor}`s rows name, `nil` to skip) and
  `added:` (`{file, line, text}` lines a diff adds; read from git when absent).
  """
  @spec kit(keyword()) :: [%{file: String.t(), line: pos_integer() | nil, message: String.t()}]
  def kit(opts \\ []) do
    root = Keyword.get(opts, :root, @root)
    kit = Keyword.get(opts, :kit, Path.join(root, @kit_dir))
    hygiene = Keyword.get_lazy(opts, :hygiene, fn -> hygiene_file(root) end)
    practices = Keyword.get(opts, :practices, Path.join(root, @practices_doc))
    added = Keyword.get_lazy(opts, :added, fn -> added_lines(root) end)
    source = Path.join(kit, "lib/axonn_test_kit.ex")

    case surface_rows(source) do
      nil ->
        []

      rows ->
        rows = rows ++ package_kit_rows(root)

        definitions = kit_definitions(kit)
        file = relative(source, root)

        entry_findings(rows, {definitions, kit, root}, practices, file) ++
          hygiene_findings(hygiene, rows, root) ++
          added_findings(added, rows) ++
          readme_findings(kit, rows, root)
    end
  end

  @doc "Raises `Mix.Error` naming every finding of `kit/1`."
  @spec check_kit(keyword()) :: :ok
  def check_kit(opts \\ []) do
    case kit(opts) do
      [] ->
        :ok

      findings ->
        Mix.raise(
          "The test kit's surface (testing/FR-055):\n" <>
            Enum.map_join(findings, "\n", &"  #{location(&1)}: #{&1.message}")
        )
    end
  end

  @doc "The kit README's surface table, generated from `rows`."
  @spec kit_table([map()]) :: String.t()
  def kit_table(rows) do
    header = "| Entry | Practice | Replaces | Example |\n| --- | --- | --- | --- |\n"

    header <>
      Enum.map_join(rows, "", fn row ->
        replaces = Enum.map_join(row.replaces, ", ", &"`#{&1}`")
        "| `#{entry_name(row.entry)}` | #{row.practice} | #{replaces} | `#{row.example}` |\n"
      end)
  end

  @doc "Rewrites the surface table in the kit's README from its rows."
  @spec write_kit_readme(Path.t()) :: :ok
  def write_kit_readme(root \\ @root) do
    kit = Path.join(root, @kit_dir)
    readme = Path.join(kit, "README.md")
    rows = surface_rows(Path.join(kit, "lib/axonn_test_kit.ex")) ++ package_kit_rows(root)
    File.write!(readme, with_table(File.read!(readme), kit_table(rows)))
  end

  defp location(%{file: file, line: nil}), do: file
  defp location(%{file: file, line: line}), do: "#{file}:#{line}"

  defp package_kit_rows(root) do
    for source <- Path.wildcard(Path.join(root, "packages/*/lib/axonn/test_kit/test.ex")),
        kit = source |> Path.relative_to(root) |> Path.split() |> Enum.take(2) |> Path.join(),
        row <- surface_rows(source) || [],
        do: Map.put(row, :kit, kit)
  end

  defp surface_rows(source) do
    with true <- File.regular?(source),
         ast when not is_nil(ast) <- parse(source),
         {:ok, literal} <- surface_literal(ast) do
      {rows, _binding} = Code.eval_quoted(literal)
      rows
    else
      _ -> nil
    end
  end

  defp surface_literal(ast) do
    {_ast, found} =
      Macro.prewalk(ast, nil, fn
        {:@, _, [{:surface, _, [literal]}]} = node, nil -> {node, {:ok, literal}}
        node, found -> {node, found}
      end)

    found || :error
  end

  defp kit_definitions(kit) do
    kit
    |> lib_files()
    |> Enum.flat_map(fn path -> path |> parse() |> kit_modules([]) end)
  end

  defp kit_modules({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    module = Module.concat(prefix ++ parts)
    statements = block(body)

    moduledoc? =
      Enum.any?(statements, fn
        {:@, _, [{:moduledoc, _, [false]}]} -> false
        {:@, _, [{:moduledoc, _, [_doc]}]} -> true
        _ -> false
      end)

    {defs, _pending} =
      Enum.flat_map_reduce(statements, nil, fn
        {:@, _, [{:doc, _, [false]}]}, _pending ->
          {[], :hidden}

        {:@, _, [{:doc, _, [_doc]}]}, _pending ->
          {[], :doc}

        {definer, _, [head | _]}, pending when definer in [:def, :defmacro, :defdelegate] ->
          case signature(head) do
            {name, min, max} -> {[{:def, module, name, min, max, pending}], nil}
            nil -> {[], nil}
          end

        {:defmodule, _, _} = nested, pending ->
          {kit_modules(nested, prefix ++ parts), pending}

        _other, pending ->
          {[], pending}
      end)

    [{:module, module, moduledoc?} | defs]
  end

  defp kit_modules({_, _, args}, prefix) when is_list(args),
    do: Enum.flat_map(args, &kit_modules(&1, prefix))

  defp kit_modules(list, prefix) when is_list(list),
    do: Enum.flat_map(list, &kit_modules(&1, prefix))

  defp kit_modules({_key, value}, prefix), do: kit_modules(value, prefix)

  defp kit_modules(_leaf, _prefix), do: []

  defp block({:__block__, _, statements}), do: statements
  defp block(statement), do: [statement]

  defp entry_findings(rows, {definitions, kit, root}, practices, file) do
    anchors = if practices && File.regular?(practices), do: File.read!(practices)

    Enum.flat_map(rows, fn row ->
      name = entry_name(row.entry)

      {definitions, kit} =
        if row[:kit],
          do: {kit_definitions(Path.join(root, row.kit)), Path.join(root, row.kit)},
          else: {definitions, kit}

      doc =
        if documented?(row, definitions), do: [], else: ["#{name} has no doc"]

      example =
        if File.regular?(Path.join(kit, row.example)),
          do: [],
          else: ["#{name} has no example: #{row.example} does not exist"]

      practice =
        if is_nil(anchors) or anchors =~ "{##{row.practice}}",
          do: [],
          else: ["#{name} names practice #{row.practice}, which has no {##{row.practice}} anchor"]

      for message <- doc ++ example ++ practice, do: %{file: file, line: nil, message: message}
    end)
  end

  defp documented?(%{entry: {:use, module}}, definitions),
    do: {:module, module, true} in definitions

  defp documented?(%{entry: {:tag, _tag}} = row, definitions),
    do: {:module, row[:doc], true} in definitions

  defp documented?(%{entry: {module, name, arity}}, definitions) do
    Enum.any?(definitions, fn
      {:def, ^module, ^name, min, max, :doc} -> arity in min..max//1
      _ -> false
    end)
  end

  defp entry_name({:use, module}), do: "use #{inspect(module)}"
  defp entry_name({:tag, tag}), do: "@tag #{inspect(tag)}"
  defp entry_name({module, name, arity}), do: "#{inspect(module)}.#{name}/#{arity}"

  defp hygiene_file(root) do
    root
    |> Path.join("{apps,packages,sdk}/*/lib/**/test_hygiene.ex")
    |> Path.wildcard()
    |> List.first()
  end

  defp hygiene_findings(nil, _rows, _root), do: []

  defp hygiene_findings(path, rows, root) do
    {_ast, rules} =
      path
      |> parse()
      |> Macro.prewalk([], fn
        {:%{}, _, pairs} = node, acc when is_list(pairs) ->
          if Keyword.keyword?(pairs) and is_binary(pairs[:instead]) and is_atom(pairs[:name]),
            do: {node, [{pairs[:name], pairs[:instead]} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    for {rule, instead} <- Enum.reverse(rules),
        not on_surface?(instead, rows),
        do: %{
          file: relative(path, root),
          line: nil,
          message:
            "hygiene rule #{inspect(rule)} names #{instead} instead, which is not on the kit's surface"
        }
  end

  defp on_surface?("@tag :" <> _exunit_tag, _rows), do: true

  defp on_surface?("use " <> module, rows),
    do: Enum.any?(rows, &(&1.entry == {:use, Module.concat([module])}))

  defp on_surface?(instead, rows) do
    case Regex.run(~r/^(?:(.+)\.)?([a-z_]\w*[!?]?)\/(\d+)$/, instead) do
      [_, qualifier, name, arity] ->
        arity = String.to_integer(arity)

        Enum.any?(rows, fn
          %{entry: {module, entry_name, ^arity}} when is_atom(module) ->
            Atom.to_string(entry_name) == name and
              (qualifier == "" or String.ends_with?(inspect(module), qualifier))

          _row ->
            false
        end)

      nil ->
        false
    end
  end

  defp added_findings(added, rows) do
    for {file, line, text} <- added,
        product_test?(file),
        {module, call} <- kit_calls(text),
        not called_on_surface?(module, call, rows),
        do: %{
          file: file,
          line: line,
          message:
            "#{module}#{if call, do: ".#{call}"} is internal to the test kit; use #{suggest(call, rows)}"
        }
  end

  defp product_test?(file), do: file =~ ~r{^apps/[^/]+/test/.*_test\.exs$}

  defp kit_calls(text) do
    calls = for [_, module, name] <- Regex.scan(@kit_call, text), do: {module, name}
    uses = for [_, module] <- Regex.scan(@kit_use, text), do: {module, nil}
    calls ++ uses
  end

  defp called_on_surface?(module, nil, rows),
    do: Enum.any?(rows, &(&1.entry == {:use, Module.concat([module])}))

  defp called_on_surface?(module, name, rows) do
    Enum.any?(rows, fn
      %{entry: {entry_module, entry_name, _arity}} when is_atom(entry_module) ->
        inspect(entry_module) == module and Atom.to_string(entry_name) == name

      _row ->
        false
    end)
  end

  defp suggest(call, rows) do
    rows
    |> Enum.filter(&match?(%{entry: {module, _, _}} when module != :use, &1))
    |> Enum.sort_by(&(-String.jaro_distance(to_string(call), Atom.to_string(elem(&1.entry, 1)))))
    |> Enum.take(3)
    |> Enum.map_join(" or ", &entry_name(&1.entry))
  end

  defp added_lines(root) do
    case System.cmd("git", ["diff", "HEAD", "--unified=0", "--no-color", "--", "apps/*/test/*"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {diff, 0} -> diff |> parse_diff() |> unrenamed()
      _failed -> []
    end
  end

  defp parse_diff(diff) do
    {lines, _state} =
      diff
      |> String.split("\n")
      |> Enum.flat_map_reduce({nil, 0}, fn
        "+++ b/" <> file, {_file, _line} ->
          {[], {file, 0}}

        "--- " <> _, state ->
          {[], state}

        "@@" <> _ = hunk, {file, _line} ->
          [_, start] = Regex.run(~r/\+(\d+)/, hunk)
          {[], {file, String.to_integer(start)}}

        "+" <> text, {file, line} when not is_nil(file) ->
          {[{file, line, text}], {file, line + 1}}

        "-" <> text, {file, _line} = state when not is_nil(file) ->
          {[{file, :removed, text}], state}

        _other, state ->
          {[], state}
      end)

    lines
  end

  defp unrenamed(lines) do
    {removed, added} = Enum.split_with(lines, &match?({_, :removed, _}, &1))

    before =
      MapSet.new(for {file, :removed, text} <- removed, key <- kit_keys(text), do: {file, key})

    Enum.reject(added, fn {file, _line, text} ->
      keys = kit_keys(text)
      keys != [] and Enum.all?(keys, &MapSet.member?(before, {file, &1}))
    end)
  end

  defp kit_keys(text) do
    for [_, module | name] <- Regex.scan(@any_kit_call, text),
        do: {String.replace(module, ~r/^[\w.]*TestKit\.?/, ""), name}
  end

  defp readme_findings(kit, rows, root) do
    readme = Path.join(kit, "README.md")

    cond do
      not File.regular?(readme) ->
        []

      with_table(File.read!(readme), kit_table(rows)) == File.read!(readme) ->
        []

      true ->
        [
          %{
            file: relative(readme, root),
            line: nil,
            message:
              "its surface table is not generated from AxonnTestKit.surface/0; " <>
                "run `mix run --no-start -e 'Code.require_file(\"ops/lib/package_surface.ex\"); Ops.PackageSurface.write_kit_readme()'`"
          }
        ]
    end
  end

  defp with_table(text, table) do
    case String.split(text, [@readme_start, @readme_end]) do
      [before, _old, rest] -> before <> @readme_start <> "\n" <> table <> @readme_end <> rest
      _unmarked -> text <> "\n" <> @readme_start <> "\n" <> table <> @readme_end <> "\n"
    end
  end

  @doc "`mix package_surface [--write]`: checks every package, or writes its baseline and ceiling."
  def main(argv) do
    packages = packages()
    files = Map.new(packages, &{&1, consumer_files(consumer_roots(&1), &1)})
    parsed = files |> Map.values() |> List.flatten() |> Enum.uniq() |> by_file()

    results =
      packages
      |> Task.async_stream(&run_package(&1, merge_uses(files[&1], parsed), argv),
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    kit =
      try do
        check_kit()
        Mix.shell().info("package_surface: the test kit's surface holds")
        []
      rescue
        error in Mix.Error -> [Exception.message(error)]
      end

    case for({:error, message} <- results, do: message) ++ kit do
      [] -> :ok
      messages -> Mix.raise(Enum.join(messages, "\n"))
    end
  end

  defp run_package(package, uses, argv) do
    if "--write" in argv do
      {baseline, ceiling} = render(package, uses)
      File.write!(Path.join(package, @baseline), baseline)
      File.write!(Path.join(package, @ceiling), ceiling)

      Mix.shell().info(
        "package_surface: wrote #{relative(package, @root)}/#{@baseline} and #{@ceiling}"
      )

      :ok
    else
      try do
        check_with(package, uses)
        Mix.shell().info("package_surface: #{relative(package, @root)} within its baseline")
        :ok
      rescue
        error in Mix.Error -> {:error, Exception.message(error)}
      end
    end
  end

  # -- files -----------------------------------------------------------------

  defp lib_files(package_root),
    do: package_root |> Path.join("lib/**/*.ex") |> Path.wildcard() |> Enum.sort()

  defp parse(path) do
    text = File.read!(path)
    key = {__MODULE__, path, :erlang.phash2(text)}

    case Process.get(key) do
      nil ->
        ast =
          case Code.string_to_quoted(text, columns: false) do
            {:ok, ast} -> ast
            {:error, _} -> nil
          end

        Process.put(key, ast)
        ast

      ast ->
        ast
    end
  end

  defp relative(path, root), do: Path.relative_to(Path.expand(path), Path.expand(root))
end
