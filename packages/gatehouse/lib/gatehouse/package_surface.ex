defmodule Gatehouse.PackageSurface do
  @moduledoc """
  A package's surface against its consumers (`platform/FR-040`), behaviour
  held as data (`platform/FR-041`), `Application` env read outside the
  package's Config module, directly or through another package's Config
  wrapper (`platform/FR-042`, `testing/FR-291`), and OS env read outside the
  `os_env_exempt:` paths (`testing/FR-291`).

  Each public function gets one class from its callers (`classes/2`). A
  function of a public or extension module is surface and gets no row: one
  no other package and no product names is reported as unused (`unused/2`).
  The other rows are `<package>/surface.baseline` and
  `<package>/options.ceiling`, which only shrink (`problems/3`).
  """

  alias Gatehouse.{Bookkeeping, Config, SourceCache}
  alias Gatehouse.Bookkeeping.AtBase
  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface.Callers

  @baseline "surface.baseline"
  # How an unused export's line starts, printed and never counted (`platform/FR-145`).
  @unused "unused: "
  @ceiling "options.ceiling"
  @package_dirs "{lib,test_kit}"
  @baseline_header "# Surface rows of this package (platform/FR-040, FR-041, FR-042); they only shrink."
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
    product_sources: "ops/canary.exs",
    product_lock: nil,
    callbacks: [],
    os_env_exempt: [],
    facades: [],
    from: nil,
    exempt: [],
    routes: [],
    default_route: nil
  ]
  @classes %{dead: "dead", test_only: "test-only"}
  @published [:public, :extension]

  @type mfa_row :: {module(), atom(), non_neg_integer()}

  @doc """
  The `package_surface:` section of the project at `root`, with its defaults.

  The `package_surface:` section of `.gatehouse.exs`: `packages:` (a glob of
  the package directories, `.` for a single project), `consumers:` (globs
  of the directories whose `lib`, `test` and `dev` call them), `products:`
  (the same, for product checkouts, or `[name: commit]`: each product of
  `product_sources:` read at that commit, `testing/FR-1022`), `product_lock:` (the `mix.lock`
  entry a product checkout depends on the packages through), `callbacks:`
  (behaviours whose callbacks a framework calls by name), `os_env_exempt:`
  (globs of the files that may read the OS env), and the facade rule of
  `testing/FR-1258`: `facades:`, `from:`, `exempt:`, `routes:` and
  `default_route:`.
  """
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
    consumer_dirs(repo_root, settings(repo_root)) |> other_dirs(package)
  end

  defp consumer_dirs(root, settings) do
    dirs =
      for glob <- settings[:consumers],
          dir <- Path.wildcard(Path.join(root, glob <> "/{lib,test_kit,test,dev}")),
          uniq: true,
          do: dir

    Enum.sort(dirs)
  end

  defp other_dirs(dirs, package) do
    own = Path.expand(package)
    Enum.reject(dirs, &(Path.expand(Path.dirname(&1)) == own))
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
  `class`, whether its module is `hidden?` (`tier: :internal`) and whether
  it is `public?` (a public or extension tier), from the callers in `uses`
  (`testing/FR-305`). The class is `callback`, `cross-package`, `product`,
  `own-package`, `test-only` or `dead`. Callers come from the compiler's call
  data of each compiled package (`Gatehouse.PackageSurface.Callers`) and from
  parsed source for test files, products and an uncompiled package. A
  function of a module that is not surface is a row only as `dead` or
  `test-only`.
  """
  def classes(package_root, %{classes: classes}) when is_binary(package_root), do: classes

  def classes(package_root, uses) do
    compiled = Map.get(uses, :compiled, %{modules: %{}, calls: %{}})
    own = Map.get_lazy(uses, :own, fn -> own_uses(package_root) end)
    products = Map.get(uses, :products)
    callbacks = Map.get(uses, :callbacks, [])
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

      callback? = Enum.any?(arities, &Callers.callback?(compiled, callbacks, module, name, &1))
      class = class_of(callback?, in?, uses, origins, own, products)

      {{module, name, max},
       %{class: class, hidden?: tiers[module] == :internal, public?: tiers[module] in @published}}
    end
  end

  defp class_of(true, _in?, _uses, _origins, _own, _products), do: :callback

  defp class_of(false, in?, uses, origins, own, products) do
    cond do
      in?.(uses) or Enum.any?(origins, &(not elem(&1, 0))) -> :cross_package
      products && in?.(products) -> :product
      in?.(own.lib) or {true, :lib} in origins -> :own_package
      in?.(own.test) or {true, :test} in origins -> :test_only
      true -> :dead
    end
  end

  defp own_uses(package_root) do
    %{
      lib: uses([Path.join(package_root, "lib")]),
      test: uses(Enum.map(~w(test_kit test dev), &Path.join(package_root, &1)))
    }
  end

  defp unused_published(package_root, uses) do
    package_root
    |> classes(uses)
    |> Enum.filter(fn {_mfa, info} ->
      info.public? and info.class in [:own_package, :test_only, :dead]
    end)
    |> Enum.group_by(fn {{module, _, _}, _} -> module end, fn {{_, name, arity}, _} ->
      {name, arity}
    end)
    |> Enum.sort()
  end

  # Every public function under `<package_root>/<dir>` as `{module, name,
  # min_arity, max_arity}`, less `@impl` and `@doc false` ones.
  @doc false
  def exports(package_root, dir \\ @package_dirs) do
    package_root
    |> files(dir)
    |> Enum.flat_map(&facts(&1).defs)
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
    for {path, facts} <- lib(package_root),
        {name, type, line} <- facts.options,
        do: {name, type, relative(path, package_root), line}
  end

  defp schema_step({:%, meta, [{:__aliases__, _, parts}, {:%{}, _, fields}]}, acc) do
    if Keyword.keyword?(fields) and Keyword.has_key?(fields, :schema),
      do: [{parts, Keyword.fetch!(fields, :schema), meta[:line]} | acc],
      else: acc
  end

  defp schema_step(_node, acc), do: acc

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
  def attributes(ast), do: prewalk(ast, %{}, &attribute_step/2)

  defp attribute_step({:@, _, [{name, _, [value]}]}, acc) when is_atom(name),
    do: Map.put_new(acc, name, value)

  defp attribute_step(_node, acc), do: acc

  defp prewalk(ast, acc, step) do
    {_, found} = Macro.prewalk(ast, acc, &{&1, step.(&1, &2)})
    found
  end

  # -- logic as data ---------------------------------------------------------

  @doc "Each evaluator call and each rule-like option or attribute held as data under `<package_root>/lib`, as `{file, line, form}`."
  @spec logic_as_data(Path.t()) :: [{String.t(), pos_integer(), String.t()}]
  def logic_as_data(package_root) do
    calls =
      for {path, facts} <- lib(package_root),
          {line, form} <- facts.evaluators,
          do: {relative(path, package_root), line, form}

    attributes =
      for {path, facts} <- lib(package_root),
          {line, name} <- facts.data,
          do: {relative(path, package_root), line, "attribute #{name}"}

    options =
      for {name, type, file, line} <- option_entries(package_root),
          name in @data_names and data_type?(type),
          do: {file, line, "option #{name}"}

    Enum.sort(calls ++ attributes ++ options)
  end

  defp evaluator_step({{:., _, [{:__aliases__, _, [:Code]}, fun]}, meta, _}, acc)
       when fun in @evaluators,
       do: [{meta[:line], "Code.#{fun}"} | acc]

  defp evaluator_step({{:., _, [:erl_eval, fun]}, meta, _}, acc),
    do: [{meta[:line], ":erl_eval.#{fun}"} | acc]

  defp evaluator_step(_node, acc), do: acc

  defp data_step({:attribute, meta, [name, type | _]}, acc) when name in @data_names,
    do: if(data_type?(type), do: [{meta[:line], name} | acc], else: acc)

  defp data_step(_node, acc), do: acc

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

    for {path, facts} <- lib(package_root),
        config not in facts.defined,
        line <- env_lines(facts.env, config),
        do: {relative(path, package_root), line}
  end

  defp env_lines(reads, config) do
    for {line, parts} <- reads,
        parts == [:Application] or config_wrapper?(parts, config),
        do: line
  end

  defp env_step({{:., _, [{:__aliases__, _, parts}, fun]}, meta, _}, acc)
       when fun in @env_reads and is_list(parts),
       do: [{meta[:line], parts} | acc]

  defp env_step(_node, acc), do: acc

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

    for {path, facts} <- lib(package_root),
        not MapSet.member?(exempt, Path.expand(path)),
        {line, variable} <- facts.os_env,
        do: {relative(path, package_root), line, variable}
  end

  defp os_env_step({{:., _, [{:__aliases__, _, parts}, fun]}, meta, args}, acc)
       when is_list(parts) and is_list(args),
       do: if(os_env_read?(parts, fun), do: [{meta[:line], variable(args)} | acc], else: acc)

  defp os_env_step(_node, acc), do: acc

  defp os_env_read?([:System], fun), do: fun in @os_env_reads
  defp os_env_read?(parts, fun), do: List.last(parts) == :Env and fun in [:get, :all]

  defp variable([name | _]) when is_binary(name), do: name
  defp variable([name | _]), do: Macro.to_string(name)
  defp variable([]), do: "*"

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
    for {path, facts} <- lib(package_root),
        line <- facts.dsl_errors,
        do: {relative(path, package_root), line}
  end

  defp raise_step({:raise, meta, [{:__aliases__, _, parts}, opts]}, acc) when is_list(opts),
    do: if(pathless?(opts), do: [{parts, meta[:line]} | acc], else: acc)

  defp raise_step({{:., meta, [{:__aliases__, _, parts}, :exception]}, _, [opts]}, acc)
       when is_list(opts),
       do: if(pathless?(opts), do: [{parts, meta[:line]} | acc], else: acc)

  defp raise_step(_node, acc), do: acc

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
    SourceCache.memoized(fn memo ->
      consumer_roots
      |> Task.async_stream(&SourceCache.memoized(memo, fn -> {&1, walk(&1)} end),
        timeout: :infinity
      )
      |> Map.new(fn {:ok, pair} -> pair end)
    end)
  end

  defp walk(root),
    do: root |> Gatehouse.SourceRules.walk("**/*.{ex,exs}") |> Enum.map(&Path.expand/1)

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
    SourceCache.memoized(fn memo ->
      files
      |> Task.async_stream(&SourceCache.memoized(memo, fn -> {&1, file_uses(&1)} end),
        ordered: false,
        timeout: :infinity
      )
      |> Map.new(fn {:ok, pair} -> pair end)
    end)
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
    facts = facts(path)
    caller = List.first(facts.defined) || path
    %{calls: Map.new(facts.calls, &{&1, caller}), names: facts.names}
  end

  # ⚠️ Remote calls keep their alias parts and local calls their name until the walk has
  # seen every alias and import of the file.
  defp collect(
         {:&, _, [{:/, _, [{{:., _, [{:__aliases__, _, parts}, fun]}, _, []}, arity]}]},
         acc
       )
       when is_atom(fun) and is_integer(arity) do
    {:ok, add_call(acc, {parts, fun, arity})}
  end

  defp collect(
         {:|>, meta, [left, {{:., _, [{:__aliases__, _, parts}, fun]}, call_meta, args}]},
         acc
       )
       when is_atom(fun) and is_list(args) do
    acc = add_call(acc, {parts, fun, length(args) + 1})
    {{:|>, meta, [left, {:__block__, call_meta, args}]}, acc}
  end

  defp collect({:|>, meta, [left, {fun, call_meta, args}]}, acc)
       when is_atom(fun) and is_list(args) and fun not in [:__aliases__, :., :__block__] do
    acc = add_local(acc, fun, length(args) + 1)
    {{:|>, meta, [left, {:__block__, call_meta, args}]}, acc}
  end

  defp collect({{:., _, [{:__aliases__, _, parts}, fun]}, _, args} = node, acc)
       when is_atom(fun) and is_list(args) do
    {node, add_call(acc, {parts, fun, length(args)})}
  end

  defp collect({fun, _, args} = node, acc) when is_atom(fun) and is_list(args),
    do: {node, add_local(acc, fun, length(args))}

  defp collect(list, acc) when is_list(list) do
    keys = for {key, _} <- list, is_atom(key), do: key
    {list, %{acc | names: keys ++ acc.names}}
  end

  defp collect(node, acc), do: {node, acc}

  defp add_call(acc, call), do: %{acc | calls: [call | acc.calls]}

  defp add_local(acc, fun, arity),
    do: %{acc | locals: [{fun, arity} | acc.locals], names: [fun | acc.names]}

  defp import_step({kind, _, [{:__aliases__, _, parts} | _]}, acc) when kind in [:import, :use],
    do: [parts | acc]

  defp import_step(_node, acc), do: acc

  @doc false
  def aliases(ast), do: prewalk(ast, %{}, &alias_step/2)

  defp alias_step({:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, suffixes} | _]}, acc) do
    for {:__aliases__, _, parts} <- suffixes,
        Enum.all?(base ++ parts, &is_atom/1),
        reduce: acc do
      acc -> Map.put(acc, List.last(parts), base ++ parts)
    end
  end

  defp alias_step({:alias, _, [{:__aliases__, _, parts}, opts]}, acc) when is_list(opts) do
    case Keyword.get(opts, :as) do
      {:__aliases__, _, [as]} when is_atom(as) -> put_alias(acc, as, parts)
      _ -> put_alias(acc, List.last(parts), parts)
    end
  end

  defp alias_step({:alias, _, [{:__aliases__, _, parts}]}, acc),
    do: put_alias(acc, List.last(parts), parts)

  defp alias_step(_node, acc), do: acc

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
  `:ok`, or `{:warned, count}` printing as reported findings every unused
  option, data form and env read `<package_root>/surface.baseline` does not
  hold, and an option count over `<package_root>/options.ceiling`. A public
  function of a public module no other package or product names is printed
  once, with its module, and passes (`platform/FR-145`): a module's tier
  already says whether others may name it.
  """
  def check(package_root, consumer_roots, exempt \\ []),
    do: check_with(package_root, uses(consumer_roots, package_root), exempt)

  defp check_with(package_root, uses, exempt),
    do: report(package_root, problems(package_root, uses, exempt))

  defp report(package_root, problems) do
    {unused, problems} = Enum.split_with(problems, &String.starts_with?(&1, @unused))

    if unused != [] do
      Mix.shell().info("""
      package_surface: #{relative(package_root, File.cwd!())}:
      #{Enum.map_join(unused, "\n", &"  #{&1}")}
      """)
    end

    case problems do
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

        {:warned, "#{relative(package_root, File.cwd!())}: #{length(problems)} reported"}
    end
  end

  @doc """
  The rows, env reads and option count of `package_root` its baseline and
  ceiling do not hold, and each OS env read outside the `exempt` files.
  `<package>/surface.baseline` holds `dead` and `test-only` rows of
  `<Module>.<name>/<arity>`, `option <name>`, `data <file> <form>` and
  `env <file> <count>` rows; `<package>/options.ceiling` holds `options <n>`.
  What a product checkout holds is only reported, except that a baseline row
  a product at its recorded commit calls fails like a stale row
  (`testing/FR-1022`).
  """
  def problems(package_root, uses, exempt \\ []),
    do: package_root |> keyed_problems(uses, exempt) |> messages()

  # `problems/3` as `{key, finding}` pairs, one per subject: an unused
  # export is `{:unused, module, {name, arity}}` until `messages/1` joins a
  # module's, and an OS env read is keyed by its file and variable, not its
  # line (`testing/FR-1249`).
  defp keyed_problems(package_root, uses, exempt) do
    path = Path.join(package_root, @baseline)
    allowed = read_baseline(path)
    measured = measure(package_root, uses)

    rows =
      for row <- measured.rows,
          row not in allowed.rows,
          do: {{:row, row}, "not in #{@baseline}: #{row}"}

    unused =
      for {module, functions} <- unused_published(package_root, uses),
          function <- functions,
          do: {{:unused, module, function}, {:unused, module, function}}

    env =
      over_allowed(:env, measured.env, allowed.env, fn file, count, limit ->
        "#{@baseline}: #{file} reads Application env #{count} times, allowed #{limit}"
      end)

    dsl_errors =
      over_allowed(:dslerror, measured.dsl_errors, allowed.dsl_errors, fn file, count, limit ->
        "#{@baseline}: #{file} raises Spark.Error.DslError without `path:` #{count} times, allowed #{limit}"
      end)

    ceiling = package_root |> Path.join(@ceiling) |> read_ceiling()

    over =
      if measured.options > ceiling,
        do: [{:options, "#{@ceiling}: #{measured.options} options > #{ceiling}"}],
        else: []

    os_env =
      for {file, line, variable} <- os_env_reads(package_root, exempt),
          do:
            {{:os_env, file, variable},
             "#{file}:#{line} reads the OS env #{variable} (platform/FR-070)"}

    moved =
      for {{:stale, key}, message} <-
            stale_rows(package_root, uses) -- stale_items(package_root, uses),
          do: {{:moved, key}, message}

    rows ++ unused ++ env ++ dsl_errors ++ over ++ os_env ++ moved
  end

  defp messages(keyed) do
    unused =
      Enum.reduce(keyed, %{}, fn
        {_key, {:unused, module, function}}, acc ->
          Map.update(acc, module, [function], &(&1 ++ [function]))

        _other, acc ->
          acc
      end)

    keyed
    |> Enum.flat_map(fn
      {_key, {:unused, module, _}} ->
        case unused[module] do
          nil -> []
          functions -> [{module, functions}]
        end

      {_key, message} ->
        [message]
    end)
    |> Enum.uniq()
    |> Enum.map(fn
      {module, functions} ->
        "#{@unused}#{inspect(module)} #{Enum.map_join(functions, ", ", fn {name, arity} -> "#{name}/#{arity}" end)}: no other package or product names it"

      message ->
        message
    end)
  end

  defp over_allowed(kind, measured, allowed, message) do
    for {file, count} <- measured,
        limit = Map.get(allowed, file, 0),
        count > limit,
        do: {{kind, file}, message.(file, count, limit)}
  end

  @doc """
  The rows of `<package_root>/surface.baseline` that no longer hold on this
  tree, each named with its caller when it has one (`testing/FR-303`,
  `testing/FR-305`).
  """
  def stale(package_root, uses), do: package_root |> stale_items(uses) |> Enum.map(&elem(&1, 1))

  defp stale_items(package_root, uses), do: stale_rows(package_root, tree_only(uses))

  defp tree_only(uses), do: uses |> Map.delete(:classes) |> Map.put(:products, nil)

  defp stale_rows(package_root, uses) do
    case File.read(Path.join(package_root, @baseline)) do
      {:ok, text} ->
        {rows, _text} =
          Bookkeeping.stale(:package_surface, text, held(measure(package_root, uses)))

        for row <- rows,
            do:
              {{:stale, row.key},
               "#{@baseline}: #{row.key} no longer holds#{why(row.key, package_root, uses)}"}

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

        {_, %{class: :product}} when class != "unused" ->
          ": it is product now" <> product_caller(uses, mfa)

        {_, %{class: now}} when class != "unused" ->
          ": it is #{now |> to_string() |> String.replace("_", "-")} now"

        {_, _} ->
          ""
      end
    else
      _ -> ""
    end
  end

  defp product_caller(%{products: %{calls: calls}}, {module, name, _arity}) do
    case Enum.find(calls, fn {{m, n, _}, _} -> m == module and n == name end) do
      {_, {caller, where}} -> ", called from #{label(caller)} in #{where}"
      nil -> ""
    end
  end

  defp product_caller(_uses, _mfa), do: ""

  defp label(caller) when is_atom(caller), do: inspect(caller)
  defp label(caller), do: Path.relative_to_cwd(caller)

  defp measure(package_root, uses) do
    unused =
      for {{module, name, arity}, %{class: class, public?: false}} <-
            classes(package_root, uses),
          row = @classes[class],
          row != nil,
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
      Enum.map_join(
        [@baseline_header | justifications(package_root)] ++
          Enum.sort(measured.rows) ++ env ++ dsl_errors,
        "",
        &(&1 <> "\n")
      )

    {baseline, "options #{measured.options}\n"}
  end

  defp justifications(package_root) do
    case File.read(Path.join(package_root, @baseline)) do
      {:ok, text} ->
        comments = text |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "#"))
        comments -- [@baseline_header]

      {:error, _} ->
        []
    end
  end

  @doc "`mix gatehouse.surface [--write | --drop-stale]`: checks every package under `root`, writes its baseline and ceiling, or drops the baseline rows that no longer hold."
  def main(argv, root \\ File.cwd!()) do
    exempt = os_env_exempt(root)

    results =
      SourceCache.memoized(fn memo ->
        contexts = contexts(root)

        contexts
        |> each_package(memo, &run_package(&1, &2, argv, root, exempt))
        |> at_base(root, memo)
        |> Kernel.++(facades(contexts, root))
        |> tap(fn _ -> SourceCache.save() end)
      end)

    case for({:error, message} <- results, do: message) do
      [] -> Gatehouse.Gates.reported(for {:warned, detail} <- results, do: detail)
      messages -> Mix.raise(Enum.join(messages, "\n"))
    end
  end

  defp facades(contexts, root) do
    compiled = Enum.find_value(contexts, %{}, fn {_package, uses} -> uses[:compiled] end)

    case facade_violations(compiled, settings(root), root) do
      [] ->
        []

      found ->
        [
          {:error,
           "package_surface: facades:\n" <>
             Enum.map_join(found, "\n", &"  #{&1}") <>
             "\nFix: call the namespace through the facade each line names."}
        ]
    end
  end

  # `testing/FR-1258`: each call into `from:` from a `lib/` module outside the
  # facades and the exempt modules, routed by the longest prefix.
  defp facade_violations(%{graph: graph, modules: modules}, settings, root) do
    from = name(settings[:from])

    if settings[:facades] == [] or is_nil(from) do
      []
    else
      allowed = [from | Enum.map(settings[:facades] ++ settings[:exempt], &name/1)]

      found =
        for {{caller, _, _} = node, callees} <- graph.edges,
            %{where: :lib, file: file, package: package} <- [modules[caller]],
            not under?(caller, allowed),
            {callee, fun, arity} = to <- callees,
            under?(callee, [from]),
            line <- Map.get(graph.lines, {node, to}, ["?"]) do
          "#{Path.join(relative(package, root), file)}:#{line}: #{inspect(caller)} calls " <>
            "#{inspect(callee)}.#{fun}/#{arity}; call it through #{route(callee, settings)}"
        end

      Enum.sort(found)
    end
  end

  defp facade_violations(_compiled, _settings, _root), do: []

  defp route(callee, settings) do
    settings[:routes]
    |> Enum.filter(fn {prefix, _facade} -> under?(callee, [name(prefix)]) end)
    |> Enum.max_by(fn {prefix, _facade} -> String.length(name(prefix)) end, fn ->
      {nil, settings[:default_route]}
    end)
    |> case do
      {_prefix, nil} -> "its facade"
      {_prefix, facade} -> inspect(facade)
    end
  end

  defp under?(module, prefixes) do
    module = inspect(module)
    Enum.any?(prefixes, &(module == &1 or String.starts_with?(module, &1 <> ".")))
  end

  defp name(nil), do: nil
  defp name(prefix) when is_binary(prefix), do: prefix
  defp name(module) when is_atom(module), do: inspect(module)

  defp each_package(contexts, memo, fun) do
    contexts
    |> Task.async_stream(
      fn {package, uses} -> SourceCache.memoized(memo, fn -> fun.(package, uses) end) end,
      timeout: :infinity,
      max_concurrency: 4
    )
    |> Enum.map(fn {:ok, result} -> result end)
  end

  # Each package's outcome once its findings that hold at the base too are
  # base notes (`testing/FR-1249`), with the notes printed as one block. The
  # base is scanned only when a finding asks for it, with no compiled
  # package, so a call only this build's compiler sees counts for the lane.
  defp at_base(results, root, memo) do
    if Enum.any?(results, &match?({:findings, _}, &1)) do
      base = base_keys(root, memo)
      {outcomes, notes} = results |> Enum.map(&settle(&1, base, root)) |> Enum.unzip()

      case AtBase.note("package_surface", List.flatten(notes), "mix gatehouse.surface --write") do
        nil -> :ok
        note -> Mix.shell().info(note)
      end

      outcomes
    else
      results
    end
  end

  defp base_keys(root, memo) do
    case AtBase.tree(root) do
      {:ok, dir} ->
        exempt = os_env_exempt(dir)

        dir
        |> contexts(compiled: false, products: false)
        |> each_package(memo, fn package, uses ->
          uses = Map.put(uses, :classes, classes(package, uses))
          keyed = keyed_problems(package, uses, exempt) ++ stale_items(package, uses)
          {relative(package, dir), Enum.map(keyed, &elem(&1, 0))}
        end)
        |> Map.new()

      :none ->
        %{}
    end
  end

  defp settle({:findings, found}, base, root) do
    keys = Map.get(base, relative(found.package, root), [])
    {problems, base_problems} = AtBase.split(found.problems, keys)
    {stale, base_stale} = AtBase.split(found.stale, keys)
    name = relative(found.package, root)

    notes =
      Enum.map(messages(base_problems) ++ Enum.map(base_stale, &elem(&1, 1)), &"#{name}: #{&1}")

    {moved, problems} =
      if pinned?(root),
        do: Enum.split_with(problems, &match?({{:moved, _}, _}, &1)),
        else: {[], problems}

    failing = Enum.map(stale ++ moved, &elem(&1, 1))

    {outcome(found.package, root, messages(problems), failing), notes}
  end

  defp settle(result, _base, _root), do: {result, []}

  defp pinned?(root), do: match?([{_, _} | _], settings(root)[:products])

  defp outcome(package, root, problems, stale) do
    reported = report(package, problems)

    case stale do
      [] ->
        Mix.shell().info("package_surface: #{relative(package, root)} within its baseline")
        reported

      stale ->
        {:error,
         "package_surface: #{relative(package, root)}:\n" <>
           Enum.map_join(stale, "\n", &"  #{&1}") <>
           "\nFix: `mix gatehouse.surface --write` drops the stale rows."}
    end
  end

  @doc """
  Each package under `root` with what calls it: `uses/2` of its consumers,
  plus `:own` (its own `lib` and its `test` and `dev`, parsed), `:products`
  (`nil` with no product checkout, or while one lacks the `product_lock:`
  entry, since a product row does not name its product), `:compiled`
  (`Callers.read/1` of every compiled package) and `:callbacks`.
  `compiled: false` reads no compiled package: a tree with no build of its
  own, such as the base tree of `testing/FR-1249`, would read this build's.
  """
  def contexts(root, opts \\ []) do
    settings = settings(root)
    packages = packages(root)
    dirs = consumer_dirs(root, settings)
    roots = Map.new(packages, &{&1, other_dirs(dirs, &1)})

    own =
      Map.new(
        packages,
        &{&1,
         %{
           lib: [Path.join(&1, "lib")],
           test: Enum.map(~w(test_kit test dev), fn dir -> Path.join(&1, dir) end)
         }}
      )

    products =
      if Keyword.get(opts, :products, true),
        do: product_roots(settings[:products], settings[:product_sources], root)

    globbed =
      (Map.values(roots) ++
         Enum.flat_map(own, fn {_, own} -> own.lib ++ own.test end) ++ [products || []])
      |> List.flatten()
      |> Enum.uniq()
      |> globbed()

    parsed = globbed |> Map.values() |> List.flatten() |> Enum.uniq() |> by_file()

    by_root = Map.new(globbed, fn {dir, files} -> {dir, merge_uses(files, parsed)} end)

    projects =
      for glob <- settings[:consumers],
          mix <- Path.wildcard(Path.join(root, glob <> "/mix.exs")),
          into: MapSet.new(packages),
          do: Path.dirname(mix)

    compiled =
      projects
      |> Enum.filter(fn _ -> Keyword.get(opts, :compiled, true) end)
      |> Enum.flat_map(fn package ->
        case Callers.ebin(package) do
          nil -> []
          ebin -> [{package, ebin}]
        end
      end)
      |> Map.new()
      |> Callers.read()

    product_uses =
      if products && Enum.all?(products, &depends?(&1, settings[:product_lock])),
        do: products |> Enum.map(&product_calls(by_root[&1], &1, root)) |> union()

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

  defp product_calls(uses, dir, root) do
    where = dir |> Path.dirname() |> Path.relative_to(Path.expand(root))
    %{uses | calls: Map.new(uses.calls, fn {mfa, caller} -> {mfa, {caller, where}} end)}
  end

  defp depends?(_dir, nil), do: true

  defp depends?(dir, entry) do
    case nearest_lock(Path.expand(dir)) do
      nil -> false
      lock -> Map.has_key?(Mix.Dep.Lock.read(lock), entry)
    end
  end

  defp nearest_lock(dir) do
    lock = Path.join(dir, "mix.lock")

    cond do
      File.regular?(lock) -> lock
      Path.dirname(dir) == dir -> nil
      true -> nearest_lock(Path.dirname(dir))
    end
  end

  defp product_roots([], _sources, _root), do: nil

  defp product_roots([{_, _} | _] = commits, sources, root) do
    sources = product_sources(sources, root)

    {read, skipped} =
      commits
      |> Enum.map(fn {name, commit} ->
        {name, commit, checkout(root, name, commit, sources[name])}
      end)
      |> Enum.split_with(&match?({_, _, {:ok, _}}, &1))

    Mix.shell().info(
      "package_surface: products: " <>
        Enum.map_join(read, ", ", fn {name, commit, _} -> "#{name}@#{commit}" end)
    )

    for {name, commit, {:error, why}} <- skipped,
        do: Mix.shell().info("package_surface: #{name}@#{commit} skipped: #{why}")

    globs = for {_, _, {:ok, dir}} <- read, glob <- [dir, Path.join([dir, "apps", "*"])], do: glob
    product_roots(globs, nil, root)
  end

  defp product_roots(globs, _sources, root) do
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

  defp product_sources(path, root) do
    file = Path.expand(path, root)
    if File.regular?(file), do: file |> Code.eval_file() |> elem(0), else: %{}
  end

  # `tmp/surface/<name>@<commit>`: a checkout of the product at the recorded
  # commit, kept between runs and never moved by another step.
  defp checkout(_root, _name, _commit, nil), do: {:error, "no git source in product_sources"}

  defp checkout(root, name, commit, source) do
    dir = Path.join(root, "tmp/surface/#{name}@#{commit}")

    if File.regular?(Path.join(dir, "mix.exs")),
      do: {:ok, dir},
      else: fetch(dir, source[:git], commit)
  end

  defp fetch(_dir, nil, _commit), do: {:error, "no git source in product_sources"}

  defp fetch(dir, git, commit) do
    part = dir <> ".part"
    File.rm_rf!(part)
    File.mkdir_p!(part)

    steps = [
      ["init", "-q"],
      ["fetch", "-q", "--depth", "1", git, commit],
      ["checkout", "-q", "--detach", "FETCH_HEAD"]
    ]

    case Enum.find_value(steps, &git_failure(part, &1)) do
      nil ->
        File.rename!(part, dir)
        {:ok, dir}

      output ->
        File.rm_rf!(part)

        {:error,
         "cannot fetch: " <> (output |> String.trim() |> String.split("\n") |> List.last())}
    end
  end

  defp git_failure(dir, args) do
    case System.cmd("git", args,
           cd: dir,
           env: [{"GIT_TERMINAL_PROMPT", "0"}],
           stderr_to_stdout: true
         ) do
      {_, 0} -> nil
      {output, _} -> output
    end
  end

  @doc """
  Rewrites `product`'s recorded commit under `package_surface: [products:]`
  in `root`'s `.gatehouse.exs` to the head of its source's ref, and returns
  that commit (`testing/FR-1022/S3`).
  """
  def bump(product, root) do
    name = String.to_atom(product)
    settings = settings(root)
    source = product_sources(settings[:product_sources], root)[name]

    {_, old} =
      List.keyfind(settings[:products], name, 0) || Mix.raise("no recorded commit for #{product}")

    git =
      source[:git] || Mix.raise("#{product} has no git source in #{settings[:product_sources]}")

    ref = source[:ref] || "main"

    head =
      case System.cmd("git", ["ls-remote", git, "refs/heads/" <> ref],
             env: [{"GIT_TERMINAL_PROMPT", "0"}],
             stderr_to_stdout: true
           ) do
        {<<sha::binary-size(40), _::binary>>, 0} -> sha
        {output, _} -> Mix.raise("cannot read #{product}'s #{ref}: #{String.trim(output)}")
      end

    path = Path.join(root, ".gatehouse.exs")
    text = File.read!(path)
    row = ~r/(\b#{product}:\s*")#{old}(")/
    Regex.match?(row, text) || Mix.raise("#{product}: \"#{old}\" is not a row of #{path}")
    File.write!(path, Regex.replace(row, text, "\\g{1}#{head}\\g{2}", global: false))
    Mix.shell().info("package_surface: #{product}@#{head}")
    head
  end

  defp run_package(package, uses, argv, root, exempt) do
    uses = Map.put(uses, :classes, classes(package, uses))

    cond do
      "--drop-stale" in argv -> drop_stale(package, uses, root)
      "--write" in argv -> write_package(package, uses, root)
      true -> check_package(package, uses, root, exempt)
    end
  end

  # The baseline less its rows that no longer hold, every other row as it
  # was (`testing/FR-303/S4`): the host prepush's derive phase writes no
  # finding into the baseline (`coding-loop/FR-389`).
  defp drop_stale(package, uses, root) do
    path = Path.join(package, @baseline)

    with {:ok, text} <- File.read(path),
         {[_ | _] = gone, kept} <-
           Bookkeeping.stale(:package_surface, text, held(measure(package, tree_only(uses)))) do
      File.write!(path, kept)

      Mix.shell().info(
        "package_surface: dropped #{length(gone)} stale rows of #{relative(package, root)}/#{@baseline}"
      )
    end

    :ok
  end

  defp write_package(package, uses, root) do
    {baseline, ceiling} = render(package, uses)
    File.write!(Path.join(package, @baseline), baseline)
    File.write!(Path.join(package, @ceiling), ceiling)

    Mix.shell().info(
      "package_surface: wrote #{relative(package, root)}/#{@baseline} and #{@ceiling}"
    )

    :ok
  end

  defp check_package(package, uses, root, exempt) do
    case {keyed_problems(package, uses, exempt), stale_items(package, uses)} do
      {[], []} ->
        Mix.shell().info("package_surface: #{relative(package, root)} within its baseline")
        :ok

      {problems, stale} ->
        {:findings, %{package: package, problems: problems, stale: stale}}
    end
  end

  # -- files -----------------------------------------------------------------

  @doc false
  def lib_files(package_root), do: files(package_root, @package_dirs)

  @doc false
  def files(package_root, dir),
    do: package_root |> Path.join(dir <> "/**/*.ex") |> Path.wildcard() |> Enum.sort()

  # One parse and one walk per file content (`testing/FR-1052`).
  defp facts(path), do: SourceCache.fetch(__MODULE__, :facts, path, &scan/1, portable: true)

  defp lib(package_root) do
    SourceCache.once({__MODULE__, :lib, package_root}, fn _ ->
      for path <- lib_files(package_root), do: {path, Map.drop(facts(path), [:calls, :names])}
    end)
  end

  @walked %{
    aliases: %{},
    attributes: %{},
    schemas: [],
    evaluators: [],
    data: [],
    env: [],
    os_env: [],
    raises: [],
    imports: [],
    uses: %{calls: [], locals: [], names: []}
  }

  defp scan(source) do
    ast =
      case Code.string_to_quoted(source, columns: false) do
        {:ok, ast} -> ast
        {:error, _} -> nil
      end

    {_, walked} = Macro.prewalk(ast, @walked, &visit/2)
    aliases = walked.aliases

    options =
      for {parts, schema, line} <- Enum.reverse(walked.schemas),
          resolve(parts, aliases) in @dsl_structs,
          {name, opts} <- schema_entries(schema, walked.attributes),
          do: {name, Keyword.get(opts, :type), line}

    dsl_errors =
      for {parts, line} <- walked.raises,
          resolve(parts, aliases) == [:Spark, :Error, :DslError],
          do: line

    %{
      defs: module_defs(ast, []),
      defined: defined(ast, []),
      options: options,
      evaluators: Enum.reverse(walked.evaluators),
      data: Enum.reverse(walked.data),
      env: Enum.sort(walked.env),
      os_env: Enum.sort(walked.os_env),
      dsl_errors: Enum.sort(dsl_errors),
      calls: calls(walked.uses, walked.imports, aliases),
      names: MapSet.new(walked.uses.names)
    }
  end

  defp calls(uses, imports, aliases) do
    imports = imports |> Enum.map(&resolve_module(&1, aliases)) |> Enum.uniq()

    remote =
      for {parts, fun, arity} <- uses.calls, do: {resolve_module(parts, aliases), fun, arity}

    remote ++ for {fun, arity} <- uses.locals, module <- imports, do: {module, fun, arity}
  end

  # ⚠️ `collect/2` hides a piped call from the rest of the walk, so the other steps read it
  # before it goes.
  defp visit(node, walked) do
    {next, uses} = collect(node, walked.uses)
    walked = observe(node, %{walked | uses: uses})

    case {node, next} do
      {{:|>, _, [_, call]}, {:|>, _, [_, {:__block__, _, _} = block]}} when call != block ->
        {next, observe(call, walked)}

      _ ->
        {next, walked}
    end
  end

  defp observe(node, walked) do
    %{
      walked
      | aliases: alias_step(node, walked.aliases),
        attributes: attribute_step(node, walked.attributes),
        schemas: schema_step(node, walked.schemas),
        evaluators: evaluator_step(node, walked.evaluators),
        data: data_step(node, walked.data),
        env: env_step(node, walked.env),
        os_env: os_env_step(node, walked.os_env),
        raises: raise_step(node, walked.raises),
        imports: import_step(node, walked.imports)
    }
  end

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
