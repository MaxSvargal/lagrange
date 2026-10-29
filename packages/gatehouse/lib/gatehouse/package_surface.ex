defmodule Gatehouse.PackageSurface do
  @moduledoc """
  A package's surface against its consumers (`platform/FR-040`), behaviour
  held as data (`platform/FR-041`), `Application` env read outside the
  package's Config module, directly or through another package's Config
  wrapper (`platform/FR-042`, `testing/FR-291`), and OS env read outside the
  `os_env_exempt:` paths (`testing/FR-291`), and names matching `old_name:`
  outside its `old_name_allowed:` prefixes (`testing/FR-292`).

  Each public function gets one class from its callers (`testing/FR-305`):
  `callback`, `cross-package`, `product`, `own-package`, `test-only` or
  `dead`. Callers come from the compiler's call data of each compiled
  package (`Gatehouse.PackageSurface.Callers`) and from parsed source for
  test files, products and an uncompiled package. A documented
  `own-package` function the baseline does not hold fails: hide it with
  `@doc false` or `tier: :internal`.

  `<package>/surface.baseline` holds `dead`, `test-only`, `own-package` and
  `product` rows of `<Module>.<name>/<arity>`, `option <name>`,
  `data <file> <form>` and `env <file> <count>` rows; `<package>/options.ceiling`
  holds `options <n>`. Both only shrink. A `product` row records the last run
  that read the products; with none to read it is kept, unverified.

  The `package_surface:` section of `.gatehouse.exs`: `packages:` (a glob of
  the package directories, `.` for a single project), `consumers:` (globs
  of the directories whose `lib`, `test` and `dev` call them), `products:`
  (the same, for product checkouts), `callbacks:` (behaviours whose
  callbacks a framework calls by name), `os_env_exempt:` (globs of the
  files that may read the OS env), `old_name:` (a regex source; `nil` turns
  the count off) and `old_name_allowed:` (the prefixes of matches that
  stay). Each package's `old-names.ceiling` holds its count; it only shrinks.
  """

  alias Gatehouse.{Bookkeeping, Config}
  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface.Callers

  @baseline "surface.baseline"
  @ceiling "options.ceiling"
  @old_ceiling "old-names.ceiling"
  @evaluators [:eval_string, :eval_quoted, :eval_file]
  @env_reads [:get_env, :fetch_env, :fetch_env!, :get_all_env, :compile_env, :compile_env!]
  @os_env_reads [:get_env, :fetch_env, :fetch_env!]
  @data_names [:rule, :rules, :expression, :condition, :script, :steps, :workflow]
  @data_types [:string, :map, :term]
  @dsl_structs [[:Spark, :Dsl, :Entity], [:Spark, :Dsl, :Section]]

  @settings [
    packages: ".",
    consumers: [],
    products: [],
    callbacks: [],
    os_env_exempt: [],
    old_name: nil,
    old_name_allowed: []
  ]
  @classes %{
    dead: "dead",
    test_only: "test-only",
    own_package: "own-package",
    product: "product"
  }

  @type mfa_row :: {module(), atom(), non_neg_integer()}

  @doc "The `package_surface:` section of the project at `root`, with its defaults."
  def settings(root),
    do: :package_surface |> Config.section(root) |> Keyword.validate!(@settings)

  @doc "Each package directory under `repo_root`: the `packages:` glob's directories with a `mix.exs`."
  def packages(repo_root \\ File.cwd!()) do
    repo_root
    |> Path.join(settings(repo_root)[:packages] <> "/mix.exs")
    |> Path.wildcard()
    |> Enum.map(&Path.dirname/1)
    |> Enum.sort()
  end

  @doc "The consumer roots of `package`: the `consumers:` directories under `repo_root` other than `package`."
  def consumer_roots(package, repo_root \\ File.cwd!()) do
    roots =
      for glob <- settings(repo_root)[:consumers],
          dir <- Path.wildcard(Path.join(repo_root, glob <> "/{lib,test,dev}")),
          Path.expand(Path.dirname(dir)) != Path.expand(package),
          uniq: true,
          do: dir

    Enum.sort(roots)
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
    do: Map.has_key?(uses.calls, {module, name, arity})

  @doc """
  Each export of `package_root` as `{module, name, max_arity}` with its
  `class` and whether its module is `hidden?` (`tier: :internal`), from the
  callers in `uses` (`testing/FR-305`).
  """
  def classes(package_root, %{classes: classes}) when is_binary(package_root), do: classes

  def classes(package_root, uses) do
    compiled = Map.get(uses, :compiled, %{modules: %{}, calls: %{}})
    own = Map.get_lazy(uses, :own, fn -> own_uses(package_root) end)
    products = Map.get(uses, :products)
    callbacks = Map.get(uses, :callbacks, [])

    recorded =
      if products, do: MapSet.new(), else: read_baseline(Path.join(package_root, @baseline)).rows

    tiers = package_root |> lib_files() |> Enum.reduce(%{}, &Map.merge(&2, References.tiers(&1)))
    package = Path.expand(package_root)

    for {module, name, min, max} <- exports(package_root), into: %{} do
      arities = Enum.to_list(min..max//1)

      origins =
        for arity <- arities,
            caller <- Map.get(compiled.calls, {module, name, arity}, []),
            %{package: from, where: where} <- [compiled.modules[caller]],
            uniq: true,
            do: {Path.expand(from) == package, where}

      in? = fn uses -> Enum.any?(arities, &called?(uses, module, name, &1)) end
      row = "#{@classes.product} #{inspect(module)}.#{name}/#{max}"

      class =
        cond do
          Enum.any?(arities, &Callers.callback?(compiled, callbacks, module, name, &1)) ->
            :callback

          in?.(uses) or Enum.any?(origins, &(not elem(&1, 0))) ->
            :cross_package

          products && in?.(products) ->
            :product

          MapSet.member?(recorded, row) ->
            :product

          in?.(own.lib) or {true, :lib} in origins ->
            :own_package

          in?.(own.test) or {true, :test} in origins ->
            :test_only

          true ->
            :dead
        end

      {{module, name, max}, %{class: class, hidden?: tiers[module] == :internal}}
    end
  end

  defp own_uses(package_root) do
    %{
      lib: uses([Path.join(package_root, "lib")]),
      test: uses(Enum.map(~w(test dev), &Path.join(package_root, &1)))
    }
  end

  @doc """
  Each documented function of `package_root` only its own package calls that
  its `surface.baseline` does not hold (`testing/FR-305`); none for a
  package with no baseline, whose rows are only reported.
  """
  def unhidden(package_root, uses) do
    path = Path.join(package_root, @baseline)
    allowed = read_baseline(path).rows

    for {{module, name, arity}, %{class: :own_package, hidden?: false}} <-
          Enum.sort(classes(package_root, uses)),
        File.exists?(path),
        row = "#{@classes.own_package} #{inspect(module)}.#{name}/#{arity}",
        row not in allowed,
        do:
          "#{inspect(module)}.#{name}/#{arity} is documented and only its own package calls it: " <>
            "add `@doc false` or give its module `tier: :internal`"
  end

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

  @doc false
  def signature({:when, _, [head | _]}), do: signature(head)

  def signature({name, _, args}) when is_atom(name) and name not in [:unquote, :__aliases__] do
    args = if is_list(args), do: args, else: []
    defaults = Enum.count(args, &match?({:\\, _, _}, &1))
    {name, length(args) - defaults, length(args)}
  end

  def signature(_head), do: nil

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

  @doc false
  def schema_entries({:@, _, [{name, _, context}]}, attributes) when is_atom(context),
    do: attributes |> Map.get(name, []) |> schema_entries(attributes)

  def schema_entries({:++, _, [left, right]}, attributes),
    do: schema_entries(left, attributes) ++ schema_entries(right, attributes)

  def schema_entries(list, _attributes) when is_list(list) do
    for {name, opts} <- list,
        is_atom(name),
        do: {name, if(Keyword.keyword?(opts), do: opts, else: [])}
  end

  def schema_entries(_other, _attributes), do: []

  @doc false
  def attributes(ast) do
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

  @doc """
  Each `Application` env read under `<package_root>/lib` outside the file
  defining `<Root>.Config`, directly or through another `*.Config` module, as
  `{file, line}`.
  """
  @spec env_reads(Path.t()) :: [{String.t(), pos_integer()}]
  def env_reads(package_root) do
    config = Module.concat(root_parts(package_root) ++ [:Config])

    for path <- lib_files(package_root),
        ast = parse(path),
        config not in defined(ast, []),
        line <- env_lines(ast, config),
        do: {relative(path, package_root), line}
  end

  defp env_lines(ast, config) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, parts}, fun]}, meta, _} = node, acc
        when fun in @env_reads and is_list(parts) ->
          if parts == [:Application] or config_wrapper?(parts, config),
            do: {node, [meta[:line] | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.sort(found)
  end

  defp config_wrapper?(parts, config),
    do:
      List.last(parts) == :Config and Enum.all?(parts, &is_atom/1) and
        Module.concat(parts) != config

  @doc """
  Each OS env read (`System.get_env`, `System.fetch_env`, `*.Env.get`) under
  `<package_root>/lib` outside the `exempt` files, as `{file, line, variable}`.
  """
  @spec os_env_reads(Path.t(), [Path.t()]) :: [{String.t(), pos_integer(), String.t()}]
  def os_env_reads(package_root, exempt \\ []) do
    exempt = MapSet.new(exempt, &Path.expand/1)

    for path <- lib_files(package_root),
        not MapSet.member?(exempt, Path.expand(path)),
        {line, variable} <- path |> parse() |> os_env_lines(),
        do: {relative(path, package_root), line, variable}
  end

  defp os_env_lines(ast) do
    {_, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, parts}, fun]}, meta, args} = node, acc
        when is_list(parts) and is_list(args) ->
          if os_env_read?(parts, fun),
            do: {node, [{meta[:line], variable(args)} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.sort(found)
  end

  defp os_env_read?([:System], fun), do: fun in @os_env_reads
  defp os_env_read?(parts, fun), do: List.last(parts) == :Env and fun in [:get, :all]

  defp variable([name | _]) when is_binary(name), do: name
  defp variable([name | _]), do: Macro.to_string(name)
  defp variable([]), do: "*"

  @doc false
  @spec old_name_rule(Path.t()) :: {Regex.t(), [String.t()]} | nil
  def old_name_rule(repo_root \\ File.cwd!()) do
    settings = settings(repo_root)

    if source = settings[:old_name],
      do: {Regex.compile!(source), settings[:old_name_allowed]}
  end

  @doc false
  @spec old_names(Path.t(), {Regex.t(), [String.t()]}) :: [
          {String.t(), pos_integer(), String.t()}
        ]
  def old_names(package_root, {pattern, allowed}) do
    for path <- lib_files(package_root),
        {text, line} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
        [name] <- Regex.scan(pattern, text),
        not String.starts_with?(name, allowed),
        do: {relative(path, package_root), line, name}
  end

  @doc false
  @spec old_name_problems(Path.t(), {Regex.t(), [String.t()]} | nil) :: [String.t()]
  def old_name_problems(_package_root, nil), do: []

  def old_name_problems(package_root, rule) do
    found = old_names(package_root, rule)
    ceiling = package_root |> Path.join(@old_ceiling) |> read_count()

    if length(found) > ceiling do
      names = found |> Enum.map(&elem(&1, 2)) |> Enum.uniq() |> Enum.join(", ")
      ["#{@old_ceiling}: #{length(found)} old names > #{ceiling} (#{names}) (testing/FR-292)"]
    else
      []
    end
  end

  defp read_count(path) do
    with {:ok, text} <- File.read(path),
         [count | _] <-
           text |> String.split("\n", trim: true) |> Enum.reject(&String.starts_with?(&1, "#")) do
      count |> String.trim() |> String.to_integer()
    else
      _ -> 0
    end
  end

  defp write_old_names(package, rule) do
    path = Path.join(package, @old_ceiling)

    case length(old_names(package, rule)) do
      0 ->
        File.rm(path)

      count ->
        File.write!(path, """
        # Old names in this package's lib outside the allowed list (testing/FR-292). Lower it; never raise it.
        #{count}
        """)
    end
  end

  @doc "The files under `repo_root` its `os_env_exempt:` globs match."
  @spec os_env_exempt(Path.t()) :: [Path.t()]
  def os_env_exempt(repo_root \\ File.cwd!()) do
    for glob <- settings(repo_root)[:os_env_exempt],
        path <- Path.wildcard(Path.join(repo_root, glob)),
        do: Path.expand(path)
  end

  @doc "Each `Spark.Error.DslError` raised under `<package_root>/lib` with no `path:`, as `{file, line}`."
  @spec dsl_errors(Path.t()) :: [{String.t(), pos_integer()}]
  def dsl_errors(package_root) do
    for path <- lib_files(package_root),
        ast = parse(path),
        line <- pathless_errors(ast),
        do: {relative(path, package_root), line}
  end

  defp pathless_errors(ast) do
    aliases = aliases(ast)
    error? = &(resolve(&1, aliases) == [:Spark, :Error, :DslError])

    {_, found} =
      Macro.prewalk(ast, [], fn
        {:raise, meta, [{:__aliases__, _, parts}, opts]} = node, acc when is_list(opts) ->
          {node, if(error?.(parts) and pathless?(opts), do: [meta[:line] | acc], else: acc)}

        {{:., meta, [{:__aliases__, _, parts}, :exception]}, _, [opts]} = node, acc
        when is_list(opts) ->
          {node, if(error?.(parts) and pathless?(opts), do: [meta[:line] | acc], else: acc)}

        node, acc ->
          {node, acc}
      end)

    Enum.sort(found)
  end

  defp pathless?(opts), do: Keyword.keyword?(opts) and not Keyword.has_key?(opts, :path)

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
  and local calls to an imported or used module, each to the first module of
  a file that makes it; `names`, every local call
  name and keyword key. Files under `<exclude>/lib` and `<exclude>/test` are
  not read.
  """
  def uses(consumer_roots, exclude \\ nil) do
    files = consumer_files(consumer_roots, exclude, globbed(consumer_roots))
    merge_uses(files, by_file(files))
  end

  defp globbed(consumer_roots) do
    Map.new(consumer_roots, fn root ->
      {root, root |> Path.join("**/*.{ex,exs}") |> Path.wildcard() |> Enum.map(&Path.expand/1)}
    end)
  end

  defp consumer_files(consumer_roots, exclude, globbed) do
    own =
      if exclude,
        do: Enum.map(~w(lib test), &(Path.join(Path.expand(exclude), &1) <> "/")),
        else: []

    consumer_roots
    |> Enum.flat_map(&Map.fetch!(globbed, &1))
    |> Enum.uniq()
    |> Enum.reject(fn path -> Enum.any?(own, &String.starts_with?(path, &1)) end)
  end

  defp by_file(files) do
    files
    |> Task.async_stream(&{&1, file_uses(&1)}, ordered: false, timeout: :infinity)
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  defp merge_uses(files, by_file),
    do: files |> Enum.map(&Map.fetch!(by_file, &1)) |> union()

  defp union(uses) do
    Enum.reduce(uses, %{calls: %{}, names: MapSet.new()}, fn uses, acc ->
      %{calls: Map.merge(uses.calls, acc.calls), names: MapSet.union(acc.names, uses.names)}
    end)
  end

  defp package_uses(package, consumer_roots, globbed, by_file, by_root) do
    consumer_roots
    |> Enum.map(fn root ->
      files = consumer_files([root], package, globbed)

      if length(files) == length(globbed[root]),
        do: by_root[root],
        else: merge_uses(files, by_file)
    end)
    |> union()
  end

  defp file_uses(path) do
    ast = parse(path)
    aliases = aliases(ast)
    imports = imports(ast, aliases)
    {_, acc} = Macro.prewalk(ast, %{calls: [], names: []}, &collect(&1, &2, aliases, imports))
    caller = ast |> defined([]) |> List.first() || path

    %{calls: Map.new(acc.calls, &{&1, caller}), names: MapSet.new(acc.names)}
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

  @doc false
  def aliases(ast) do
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

  @doc false
  def resolve([head | rest] = parts, aliases) when is_atom(head) do
    case Map.fetch(aliases, head) do
      {:ok, full} -> full ++ rest
      :error -> parts
    end
  end

  def resolve(parts, _aliases), do: parts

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
  def check(package_root, consumer_roots, exempt \\ []),
    do: check_with(package_root, uses(consumer_roots, package_root), exempt)

  defp check_with(package_root, uses, exempt) do
    case problems(package_root, uses, exempt) do
      [] ->
        :ok

      problems ->
        Mix.shell().info("""
        reported: package_surface: #{relative(package_root, File.cwd!())}:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: call it from a consumer, make it `defp`, `@doc false` or `@impl`, or delete it;
        move an env read into the package's Config module; read the OS env in the
        product's runtime config and pass the value as configuration.
        """)

        :ok
    end
  end

  @doc """
  The rows, env reads and option count of `package_root` its baseline and
  ceiling do not hold, and each OS env read outside the `exempt` files.
  """
  def problems(package_root, uses, exempt \\ []) do
    path = Path.join(package_root, @baseline)
    allowed = read_baseline(path)
    measured = measure(package_root, uses)
    ratcheted? = File.exists?(path)

    rows =
      for row <- measured.rows,
          row not in allowed.rows,
          not (ratcheted? and String.starts_with?(row, @classes.own_package <> " ")),
          do: "not in #{@baseline}: #{row}"

    unverified =
      case Map.get(uses, :products, :absent) do
        nil ->
          case Enum.count(measured.rows, &String.starts_with?(&1, @classes.product <> " ")) do
            0 -> []
            n -> ["product rows unverified: #{n}, no product checkout under `products:`"]
          end

        _read ->
          []
      end

    env =
      for {file, count} <- measured.env,
          count > Map.get(allowed.env, file, 0),
          do:
            "#{@baseline}: #{file} reads Application env #{count} times, allowed #{Map.get(allowed.env, file, 0)}"

    dsl_errors =
      for {file, count} <- measured.dsl_errors,
          count > Map.get(allowed.dsl_errors, file, 0),
          do:
            "#{@baseline}: #{file} raises Spark.Error.DslError without `path:` #{count} times, allowed #{Map.get(allowed.dsl_errors, file, 0)}"

    ceiling = package_root |> Path.join(@ceiling) |> read_ceiling()

    over =
      if measured.options > ceiling,
        do: ["#{@ceiling}: #{measured.options} options > #{ceiling}"],
        else: []

    os_env =
      for {file, line, variable} <- os_env_reads(package_root, exempt),
          do: "#{file}:#{line} reads the OS env #{variable} (platform/FR-070)"

    rows ++ unverified ++ env ++ dsl_errors ++ over ++ os_env
  end

  @doc """
  The rows of `<package_root>/surface.baseline` that no longer hold, each
  named with its caller when it has one (`testing/FR-303`).
  """
  def stale(package_root, uses) do
    case File.read(Path.join(package_root, @baseline)) do
      {:ok, text} ->
        {rows, _text} =
          Bookkeeping.stale(:package_surface, text, held(measure(package_root, uses)))

        for row <- rows,
            do: "#{@baseline}: #{row.key} no longer holds#{why(row.key, package_root, uses)}"

      {:error, _} ->
        []
    end
  end

  defp held(measured) do
    counted =
      for {kind, counts} <- [env: measured.env, dslerror: measured.dsl_errors],
          {file, count} <- counts,
          count > 0,
          do: "#{kind} #{file}"

    MapSet.new(measured.rows ++ counted)
  end

  defp why(row, package_root, uses) do
    with [_, class, module, name, arity] <-
           Regex.run(
             ~r{\A(dead|test-only|own-package|product|unused) (.+)\.([^./]+)/(\d+)\z},
             row
           ) do
      mfa = {Module.concat([module]), String.to_atom(name), String.to_integer(arity)}

      case {Map.fetch(uses.calls, mfa), classes(package_root, uses)[mfa]} do
        {{:ok, caller}, _} ->
          ": #{label(caller)} calls it"

        {_, nil} ->
          ": no public export is named so"

        {_, %{class: now}} when class != "unused" ->
          ": it is #{now |> to_string() |> String.replace("_", "-")} now"

        {_, _} ->
          ""
      end
    else
      _ -> ""
    end
  end

  defp label(caller) when is_atom(caller), do: inspect(caller)
  defp label(caller), do: Path.relative_to_cwd(caller)

  defp measure(package_root, uses) do
    unused =
      for {{module, name, arity}, %{class: class, hidden?: hidden?}} <-
            classes(package_root, uses),
          row = @classes[class],
          row != nil,
          not (class == :own_package and hidden?),
          uniq: true,
          do: "#{row} #{inspect(module)}.#{name}/#{arity}"

    options = for name <- unused_options_in(package_root, uses), do: "option #{name}"

    data =
      for {file, _line, form} <- logic_as_data(package_root),
          uniq: true,
          do: "data #{file} #{form}"

    env = package_root |> env_reads() |> Enum.frequencies_by(&elem(&1, 0))

    dsl_errors = package_root |> dsl_errors() |> Enum.frequencies_by(&elem(&1, 0))

    %{
      rows: unused ++ options ++ data,
      env: env,
      dsl_errors: dsl_errors,
      options: length(options(package_root))
    }
  end

  defp read_baseline(path) do
    lines =
      case File.read(path) do
        {:ok, text} -> text |> String.split("\n") |> Enum.map(&String.trim/1)
        {:error, _} -> []
      end

    lines = Enum.reject(lines, &(&1 == "" or String.starts_with?(&1, "#")))

    counts = fn kind ->
      for line <- lines,
          [^kind, file, count] <- [String.split(line)],
          into: %{},
          do: {file, String.to_integer(count)}
    end

    rows =
      lines
      |> Enum.reject(&(String.starts_with?(&1, "env ") or String.starts_with?(&1, "dslerror ")))
      |> MapSet.new()

    %{rows: rows, env: counts.("env"), dsl_errors: counts.("dslerror")}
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

    dsl_errors =
      for {file, count} <- Enum.sort(measured.dsl_errors), do: "dslerror #{file} #{count}"

    baseline =
      "# Surface rows of this package (platform/FR-040, FR-041, FR-042); they only shrink.\n" <>
        Enum.map_join(Enum.sort(measured.rows) ++ env ++ dsl_errors, "", &(&1 <> "\n"))

    {baseline, "options #{measured.options}\n"}
  end

  @doc "`mix gatehouse.surface [--write]`: checks every package under `root`, or writes its baseline and ceiling."
  def main(argv, root \\ File.cwd!()) do
    exempt = os_env_exempt(root)
    rule = old_name_rule(root)

    results =
      root
      |> contexts()
      |> Task.async_stream(
        fn {package, uses} -> run_package(package, uses, argv, root, {exempt, rule}) end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, result} -> result end)

    case for({:error, message} <- results, do: message) do
      [] -> :ok
      messages -> Mix.raise(Enum.join(messages, "\n"))
    end
  end

  @doc """
  Each package under `root` with what calls it: `uses/2` of its consumers,
  plus `:own` (its own `lib` and its `test` and `dev`, parsed), `:products`
  (`nil` with no product checkout), `:compiled` (`Callers.read/1` of every
  compiled package) and `:callbacks`.
  """
  def contexts(root) do
    settings = settings(root)
    packages = packages(root)
    roots = Map.new(packages, &{&1, consumer_roots(&1, root)})

    own =
      Map.new(
        packages,
        &{&1,
         %{
           lib: [Path.join(&1, "lib")],
           test: Enum.map(~w(test dev), fn dir -> Path.join(&1, dir) end)
         }}
      )

    products = product_roots(settings[:products], root)

    globbed =
      (Map.values(roots) ++
         Enum.flat_map(own, fn {_, own} -> own.lib ++ own.test end) ++ [products || []])
      |> List.flatten()
      |> Enum.uniq()
      |> globbed()

    parsed = globbed |> Map.values() |> List.flatten() |> Enum.uniq() |> by_file()

    by_root =
      globbed
      |> Task.async_stream(fn {dir, files} -> {dir, merge_uses(files, parsed)} end,
        timeout: :infinity
      )
      |> Map.new(fn {:ok, pair} -> pair end)

    projects =
      for glob <- settings[:consumers],
          mix <- Path.wildcard(Path.join(root, glob <> "/mix.exs")),
          into: MapSet.new(packages),
          do: Path.dirname(mix)

    compiled =
      projects
      |> Enum.flat_map(fn package ->
        case Callers.ebin(package) do
          nil -> []
          ebin -> [{package, ebin}]
        end
      end)
      |> Map.new()
      |> Callers.read()

    product_uses = if products, do: products |> Enum.map(&by_root[&1]) |> union()

    for package <- packages, into: %{} do
      uses = package_uses(package, roots[package], globbed, parsed, by_root)

      {package,
       Map.merge(uses, %{
         own: %{
           lib: own[package].lib |> Enum.map(&by_root[&1]) |> union(),
           test: own[package].test |> Enum.map(&by_root[&1]) |> union()
         },
         products: product_uses,
         compiled: compiled,
         callbacks: settings[:callbacks]
       })}
    end
  end

  defp product_roots(globs, root) do
    dirs =
      for glob <- globs,
          dir <- Path.wildcard(Path.expand(glob, root)),
          File.exists?(Path.join(dir, "mix.exs")),
          sub <- ~w(lib test dev),
          File.dir?(Path.join(dir, sub)),
          uniq: true,
          do: Path.join(dir, sub)

    if dirs != [], do: Enum.sort(dirs)
  end

  defp run_package(package, uses, argv, root, {exempt, rule}) do
    uses = Map.put(uses, :classes, classes(package, uses))

    if "--write" in argv do
      {baseline, ceiling} = render(package, uses)
      File.write!(Path.join(package, @baseline), baseline)
      File.write!(Path.join(package, @ceiling), ceiling)
      if rule, do: write_old_names(package, rule)

      Mix.shell().info(
        "package_surface: wrote #{relative(package, root)}/#{@baseline} and #{@ceiling}"
      )

      :ok
    else
      check_with(package, uses, exempt)
      report_old_names(package, rule)

      case {stale(package, uses), unhidden(package, uses)} do
        {[], []} ->
          Mix.shell().info("package_surface: #{relative(package, root)} within its baseline")
          :ok

        {stale, unhidden} ->
          {:error,
           "package_surface: #{relative(package, root)}:\n" <>
             Enum.map_join(stale ++ unhidden, "\n", &"  #{&1}") <>
             "\nFix: hide an own-package function; then `mix gatehouse.surface --write` drops the stale rows."}
      end
    end
  end

  defp report_old_names(package, rule) do
    case old_name_problems(package, rule) do
      [] ->
        :ok

      problems ->
        Mix.shell().info("""
        reported: package_surface: #{relative(package, File.cwd!())}:
        #{Enum.map_join(problems, "\n", &"  #{&1}")}
        Fix: name it `lagrange`/`LAGRANGE_` (read the old name too for one pin), or lower the ceiling.
        """)
    end
  end

  # -- files -----------------------------------------------------------------

  @doc false
  def lib_files(package_root),
    do: package_root |> Path.join("lib/**/*.ex") |> Path.wildcard() |> Enum.sort()

  @doc false
  def parse(path) do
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
