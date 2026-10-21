defmodule Ops.TestClosure do
  @moduledoc """
  Each test file's closure: the repository files whose change can change its
  outcome (`testing/FR-001`), the tests a diff selects (`testing/FR-002`) and
  the content key a pass is recorded under (`testing/FR-003`). A string
  literal naming a repository file, or a glob without `**`, is an edge to the
  files it names. A test that declares `@moduletag closure: :tree` scans the
  source tree, so its closure holds every source file.

  Not compiled into any application: `mix test.affected`, `mix test.lanes`
  and the contract graders load it with `Code.require_file/2`.

  Every function taking `opts` accepts `ports: %{port => implementation}` in
  place of reading `ops/ports.exs` and the test configuration.
  """

  @source ~r{^(?:(?:apps|packages|sdk)/[^/]+/(?:lib|dev|test)/.+\.ex|(?:apps|packages|sdk)/[^/]+/test/support/.+\.exs|ops/lib/.+\.ex)$}
  @test ~r{^(?:apps|packages|sdk)/[^/]+/test/(?!promoted/(?:.*/)?support/).+_test\.exs$}
  @global ~r{^(?:mix\.lock|config/.+|(?:apps|packages)/[^/]+/priv/repo/(?:migrations/.+|splits\.exs)|apps/[^/]+/test/test_helper\.exs)$}

  @machine_global ~r/@(?:module|describe)?tag\s*\(?\s*(?::machine_global\b|machine_global:\s*true)/
  @shares_the_machine ~r/@(?:module|describe)?tag\s*\(?\s*(?::tmp_dir\b|tmp_dir:|:integration_docker\b|:(?:a11y|playwright)\b|(?:a11y|playwright):\s*true\b)|System\.cmd\(\s*"mix",\s*\["test"|^\s*use\s+AxonnWeb\.(?:BrowserCase|ResponsivenessConformance)\b|^\s*use\s+AxonnWeb\.Journey\s*,[^\n]*\bbrowser:\s*true\b/m
  @tree ~r/@moduletag\s*\(?\s*closure:\s*:tree\b/
  @scan 2

  defmodule Graph do
    @moduledoc "The reference graph of one tree, built once per invocation."
    defstruct [:root, tests: [], edges: %{}, globals: [], names: %{}, defs: %{}, hashes: %{}]
  end

  @doc "Every module defined in the source tree, with the file defining it."
  def index(root) do
    root
    |> build()
    |> Map.fetch!(:defs)
    |> Map.new(fn {module, [path | _]} -> {Module.concat(module), path} end)
  end

  @doc "Each file's direct edges to other repository files."
  def references(root, opts \\ []), do: build(root, opts).edges

  def closure(root, test, opts \\ []), do: root |> build(opts) |> closure_in(test)

  def key(root, test, opts \\ []) do
    graph = build(root, opts)
    graph |> keys_in([test]) |> Map.fetch!(test)
  end

  @doc "`[{test, changed file that selects it}]`, sorted by test."
  def affected(root, changed, opts \\ []), do: root |> build(opts) |> affected_in(changed, opts)

  @doc "The test files whose key has no recorded pass in `store`."
  def unpassed(root, store, opts \\ []), do: root |> build(opts) |> unpassed_in(store)

  def tests(%Graph{tests: tests}), do: tests

  def machine_global?(%Graph{root: root}, test) do
    Regex.match?(@machine_global, File.read!(Path.join(root, test)))
  end

  @doc """
  Whether `test` cannot run beside another seed of itself: it is machine-global,
  writes a `:tmp_dir` (a fixed path under its app), drives the Docker sandbox, or runs `mix test` in a child.
  """
  def shares_the_machine?(%Graph{root: root} = graph, test) do
    machine_global?(graph, test) or
      Regex.match?(@shares_the_machine, File.read!(Path.join(root, test)))
  end

  @doc "Whether `path` is a test-tree file other than a test helper."
  def test_tree?(path) do
    Regex.match?(~r{^(?:apps|packages|sdk)/[^/]+/test/}, path) and
      Path.basename(path) != "test_helper.exs"
  end

  @doc "The repository-relative app directory a test file runs in."
  def app_dir(test), do: test |> Path.split() |> Enum.take(2) |> Path.join()

  @doc """
  The graph of `root`. `cache:` names a file holding each source's parse by
  content hash, read before and rewritten after.
  """
  def build(root, opts \\ []) do
    files = list(root)
    sources = Enum.filter(files, &Regex.match?(@source, &1))
    tests = Enum.filter(files, &Regex.match?(@test, &1))
    globals = Enum.filter(files, &Regex.match?(@global, &1))
    hashes = hash_all(Enum.uniq(sources ++ tests ++ globals), root)
    scans = scan_all(root, Enum.uniq(sources ++ tests), hashes, opts[:cache])

    defs = group(for {path, scan} <- scans, module <- scan.defs, do: {module, path})
    impls = group(for {path, scan} <- scans, target <- scan.impl_for, do: {target, path})
    wiring = wiring(root, opts)
    listed = MapSet.new(files)

    edges =
      Map.new(scans, fn {path, scan} ->
        referenced = Enum.flat_map(scan.refs, &resolve(&1, defs))

        wired =
          Enum.flat_map(scan.defs, fn module ->
            Enum.flat_map(Map.get(wiring, module, []), &resolve(&1, defs)) ++
              Map.get(impls, module, [])
          end)

        files = Enum.filter(scan.files, &MapSet.member?(listed, &1))
        {path, (referenced ++ wired ++ files) |> Enum.uniq() |> List.delete(path)}
      end)

    edges =
      tests
      |> Enum.filter(&Regex.match?(@tree, File.read!(Path.join(root, &1))))
      |> Enum.reduce(edges, fn test, edges ->
        Map.update(edges, test, sources, &Enum.uniq(&1 ++ sources))
      end)

    %Graph{
      root: root,
      tests: tests,
      edges: edges,
      globals: globals,
      names: Map.new(scans, fn {path, scan} -> {path, scan.refs} end),
      defs: defs,
      hashes: hashes
    }
  end

  @doc "Each module the `paths` under `root` define, with the paths defining it."
  def defs(root, paths) do
    paths
    |> Task.async_stream(&{&1, parse(Path.join(root, &1)).defs},
      ordered: false,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, {path, modules}} -> Enum.map(modules, &{&1, path}) end)
    |> group()
  end

  defp list(root) do
    files =
      if File.exists?(Path.join(root, ".git")) do
        {out, 0} =
          System.cmd("git", ~w(ls-files -z --cached --others --exclude-standard), cd: root)

        String.split(out, <<0>>, trim: true)
      else
        root
        |> Path.join("**")
        |> Path.wildcard()
        |> Enum.map(&Path.relative_to(&1, root))
      end

    files |> Enum.filter(&File.regular?(Path.join(root, &1))) |> Enum.uniq() |> Enum.sort()
  end

  def closure_in(%Graph{} = graph, test) do
    graph.edges
    |> reach([test])
    |> MapSet.union(MapSet.new(graph.globals ++ local_globals(graph.root, test)))
  end

  @doc "Each test's key, over the closure paths `keep` accepts."
  def keys_in(%Graph{root: root} = graph, tests, keep \\ fn _path -> true end) do
    chunk = max(div(length(tests), System.schedulers_online()), 1)

    tests
    |> Enum.chunk_every(chunk)
    |> Task.async_stream(
      fn tests ->
        closures = Map.new(tests, &{&1, MapSet.filter(closure_in(graph, &1), keep)})

        missing =
          for {_test, closure} <- closures,
              path <- closure,
              not is_map_key(graph.hashes, path),
              uniq: true,
              do: path

        hashes = Map.merge(graph.hashes, hash_all(missing, root))
        Enum.map(closures, fn {test, closure} -> {test, digest(closure, hashes)} end)
      end,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, keys} -> keys end)
    |> Map.new()
  end

  defp digest(closure, hashes) do
    closure
    |> Enum.sort()
    |> Enum.map(&[&1, 0, Map.fetch!(hashes, &1), ?\n])
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  def affected_in(%Graph{} = graph, changed, opts \\ []) do
    changed = changed |> Enum.map(&Path.relative_to(&1, graph.root)) |> Enum.uniq() |> Enum.sort()
    globals = MapSet.new(graph.globals)
    reverse = reverse(graph.edges)
    tests = MapSet.new(graph.tests)

    seeds =
      Enum.map(changed, &{&1, [&1]}) ++
        for {path, modules} <- Keyword.get(opts, :removed, []) do
          {path,
           for({file, names} <- graph.names, Enum.any?(names, &removed?(&1, modules)), do: file)}
        end

    seeds
    |> Enum.sort()
    |> Enum.reduce(%{}, fn {cause, starts}, acc ->
      selected =
        cond do
          MapSet.member?(globals, cause) ->
            graph.tests

          local_global?(cause) ->
            Enum.filter(graph.tests, &(cause in local_globals(graph.root, &1)))

          true ->
            reverse |> reach(starts) |> Enum.filter(&MapSet.member?(tests, &1))
        end

      Enum.reduce(selected, acc, &Map.put_new(&2, &1, cause))
    end)
    |> Enum.sort()
  end

  def unpassed_in(%Graph{} = graph, store, tests \\ nil) do
    graph
    |> keys_in(tests || graph.tests)
    |> Enum.reject(fn {_test, key} -> __MODULE__.Store.passed?(store, key) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  @doc "The module names a source defines, for a file no longer in the tree."
  def defined(source) do
    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        ast |> walk(%{module: nil, aliases: %{}}, empty()) |> elem(1) |> Map.fetch!(:defs)

      _ ->
        []
    end
  end

  defp removed?(name, modules) do
    Enum.any?(modules, &(name == &1 or List.starts_with?(name, &1)))
  end

  defp local_global?(path), do: Path.basename(path) in ["mix.exs", "test_helper.exs"]

  defp local_globals(root, test) do
    app = app_dir(test)

    for path <- [Path.join(app, "mix.exs"), Path.join(app, "test/test_helper.exs")],
        File.regular?(Path.join(root, path)),
        do: path
  end

  defp reach(edges, starts) do
    do_reach(edges, starts, MapSet.new(starts))
  end

  defp do_reach(_edges, [], seen), do: seen

  defp do_reach(edges, [path | rest], seen) do
    next = edges |> Map.get(path, []) |> Enum.reject(&MapSet.member?(seen, &1))
    do_reach(edges, next ++ rest, Enum.reduce(next, seen, &MapSet.put(&2, &1)))
  end

  defp reverse(edges) do
    for {from, tos} <- edges, to <- tos, reduce: %{} do
      acc -> Map.update(acc, to, [from], &[from | &1])
    end
  end

  defp hash_all(paths, root) do
    paths
    |> Task.async_stream(
      fn path ->
        digest =
          case File.read(Path.join(root, path)) do
            {:ok, body} -> :crypto.hash(:sha256, body) |> Base.encode16(case: :lower)
            {:error, _} -> "missing"
          end

        {path, digest}
      end,
      ordered: false,
      timeout: :infinity
    )
    |> Map.new(fn {:ok, pair} -> pair end)
  end

  defp group(pairs) do
    pairs
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {key, values} -> {key, values |> Enum.uniq() |> Enum.sort()} end)
  end

  defp resolve(parts, defs) do
    parts
    |> prefixes()
    |> Enum.find_value([], &Map.get(defs, &1))
  end

  defp prefixes([_] = parts), do: [parts]

  defp prefixes(parts) do
    for length <- length(parts)..2//-1, do: Enum.take(parts, length)
  end

  defp wiring(root, opts) do
    case Keyword.fetch(opts, :ports) do
      {:ok, ports} -> Map.new(ports, fn {port, impl} -> {split(port), [split(impl)]} end)
      :error -> configured_wiring(root)
    end
  end

  defp configured_wiring(root) do
    ports_file = Path.join(root, "ops/ports.exs")
    config_file = Path.join(root, "config/config.exs")

    if File.regular?(ports_file) and File.regular?(config_file) do
      {ports, _binding} = Code.eval_file(ports_file)
      config = Config.Reader.read!(config_file, env: :test, target: :host)

      port_edges =
        for {port, app, path} <- ports, impl = get_in(config, [app | path]), is_atom(impl) do
          {split(port), [split(impl)]}
        end

      cut = MapSet.new(ports, fn {_port, app, path} -> [app | path] end)

      config_edges =
        for {app, entries} <- config,
            {key, value} <- entries,
            module?(key),
            modules = value |> without_ports([app, key], cut) |> modules_in(),
            modules != [] do
          {split(key), Enum.map(modules, &split/1)}
        end

      (port_edges ++ config_edges)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {key, lists} -> {key, lists |> Enum.concat() |> Enum.uniq()} end)
    else
      %{}
    end
  end

  defp without_ports(value, prefix, cut) when is_list(value) do
    if Keyword.keyword?(value) do
      for {key, sub} <- value, not MapSet.member?(cut, prefix ++ [key]), do: {key, sub}
    else
      value
    end
  end

  defp without_ports(value, _prefix, _cut), do: value

  defp modules_in(value) when is_atom(value), do: if(module?(value), do: [value], else: [])
  defp modules_in(value) when is_list(value), do: Enum.flat_map(value, &modules_in/1)
  defp modules_in(value) when is_tuple(value), do: value |> Tuple.to_list() |> modules_in()

  defp modules_in(value) when is_map(value) and not is_struct(value),
    do: value |> Map.to_list() |> modules_in()

  defp modules_in(_value), do: []

  defp module?(atom) when is_atom(atom), do: String.starts_with?(Atom.to_string(atom), "Elixir.")
  defp module?(_), do: false

  defp split(module), do: module |> Module.split() |> Enum.map(&String.to_atom/1)

  defp scan_all(root, paths, hashes, cache) do
    cached = read_cache(cache)

    {hits, misses} =
      paths
      |> Enum.map(&{&1, Map.fetch!(hashes, &1)})
      |> Enum.split_with(fn {_path, hash} -> is_map_key(cached, {@scan, hash}) end)

    parsed =
      misses
      |> Task.async_stream(fn {path, hash} -> {path, hash, parse(Path.join(root, path))} end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, scan} -> scan end)

    scans =
      Enum.map(hits, fn {path, hash} -> {path, hash, Map.fetch!(cached, {@scan, hash})} end) ++
        parsed

    write_cache(cache, Map.new(scans, fn {_path, hash, raw} -> {{@scan, hash}, raw} end), cached)
    Map.new(scans, fn {path, _hash, raw} -> {path, resolve_files(root, path, raw)} end)
  end

  defp read_cache(nil), do: %{}

  defp read_cache(cache) do
    case File.read(cache) do
      {:ok, binary} -> :erlang.binary_to_term(binary)
      {:error, _} -> %{}
    end
  rescue
    ArgumentError -> %{}
  end

  defp write_cache(nil, _scans, _cached), do: :ok
  defp write_cache(_cache, scans, scans), do: :ok

  defp write_cache(cache, scans, _cached) do
    File.mkdir_p!(Path.dirname(cache))
    tmp = cache <> ".#{System.unique_integer([:positive])}"
    File.write!(tmp, :erlang.term_to_binary(scans))
    File.rename!(tmp, cache)
  end

  defp parse(full) do
    with {:ok, source} <- File.read(full),
         {:ok, ast} <- Code.string_to_quoted(source, emit_warnings: false) do
      {_env, acc} = walk(ast, %{module: nil, aliases: %{}}, empty())
      Map.new(acc, fn {field, values} -> {field, Enum.uniq(values)} end)
    else
      _ -> empty()
    end
  end

  defp resolve_files(root, path, raw) do
    root = Path.expand(root)
    full = Path.join(root, path)
    dir = Path.dirname(full)

    files =
      Enum.flat_map(raw.strings, fn literal ->
        [Path.expand(literal, dir), Path.expand(literal, root)]
        |> Enum.map(&regular_files/1)
        |> Enum.find([], &(&1 != []))
      end) ++
        Enum.flat_map(raw.embeds, &Path.wildcard(Path.join(dir, &1 <> ".heex"))) ++
        Enum.filter([Path.rootname(full) <> ".html.heex"], &File.regular?/1)

    files =
      files
      |> Enum.map(&Path.relative_to(&1, root))
      |> Enum.reject(&String.starts_with?(&1, ["/", ".."]))
      |> Enum.uniq()

    %{defs: raw.defs, refs: raw.refs, impl_for: raw.impl_for, files: files}
  end

  defp regular_files(full) do
    if String.contains?(full, "*"),
      do: full |> Path.wildcard() |> Enum.filter(&File.regular?/1),
      else: Enum.filter([full], &File.regular?/1)
  end

  defp empty, do: %{defs: [], refs: [], impl_for: [], strings: [], embeds: []}

  defp add(acc, field, value), do: Map.update!(acc, field, &[value | &1])

  defp walk({:__block__, _, exprs}, env, acc) when is_list(exprs) do
    Enum.reduce(exprs, {env, acc}, fn expr, {env, acc} -> walk(expr, env, acc) end)
  end

  defp walk({kind, _, [{:__aliases__, _, raw} | _] = args}, env, acc)
       when kind in [:defmodule, :defprotocol] do
    module = nested_name(raw, env)
    body = args |> Enum.drop(1) |> Enum.filter(&is_list/1) |> Enum.concat()
    outer = nest_alias(raw, env)
    inner = %{outer | module: module}
    {_inner, acc} = walk(body, inner, add(acc, :defs, module))
    {outer, acc}
  end

  defp walk({:defimpl, _, [protocol | rest]}, env, acc) do
    keywords = rest |> Enum.filter(&is_list/1) |> Enum.concat()
    protocol_name = expand_ast(protocol, env)

    targets =
      case Keyword.fetch(keywords, :for) do
        {:ok, list} when is_list(list) -> Enum.map(list, &expand_ast(&1, env))
        {:ok, one} -> [expand_ast(one, env)]
        :error -> [env.module]
      end
      |> Enum.reject(&is_nil/1)

    acc =
      if protocol_name, do: add(acc, :refs, protocol_name), else: acc

    acc =
      Enum.reduce(targets, acc, fn target, acc ->
        acc = add(acc, :impl_for, target)

        if protocol_name,
          do: add(acc, :defs, protocol_name ++ target),
          else: acc
      end)

    {_env, acc} = walk(Keyword.drop(keywords, [:for]), env, acc)
    {env, acc}
  end

  defp walk({directive, _, [{{:., _, [base, :{}]}, _, suffixes} | _]}, env, acc)
       when directive in [:alias, :require] do
    case expand_ast(base, env) do
      nil ->
        {env, acc}

      base ->
        Enum.reduce(suffixes, {env, acc}, fn
          {:__aliases__, _, parts}, {env, acc} when is_list(parts) ->
            full = base ++ parts
            {put_alias(env, List.last(parts), full), add(acc, :refs, full)}

          _other, state ->
            state
        end)
    end
  end

  defp walk({directive, _, [target | rest]}, env, acc) when directive in [:alias, :require] do
    case expand_ast(target, env) do
      nil ->
        walk_children([target | rest], env, acc)

      full ->
        acc = add(acc, :refs, full)

        case rest do
          [opts] when is_list(opts) ->
            case Keyword.get(opts, :as) do
              {:__aliases__, _, [name]} -> {put_alias(env, name, full), acc}
              _ when directive == :alias -> {put_alias(env, List.last(full), full), acc}
              _ -> {env, acc}
            end

          [] when directive == :alias ->
            {put_alias(env, List.last(full), full), acc}

          _ ->
            {env, acc}
        end
    end
  end

  defp walk({:embed_templates, _, [pattern | _]} = node, env, acc) when is_binary(pattern) do
    {_env, acc} = walk_children(elem(node, 2), env, add(acc, :embeds, pattern))
    {env, acc}
  end

  defp walk({{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, args}, env, acc) do
    parts =
      case args do
        [list] when is_list(list) -> concat_parts(list, env)
        [{:sigil_w, _, _} = sigil] -> concat_parts([sigil], env)
        many -> concat_parts(many, env)
      end

    acc = if parts == [], do: acc, else: add(acc, :refs, parts)
    walk_children(args, env, acc)
  end

  defp walk({:__aliases__, _, _} = node, env, acc) do
    case expand_ast(node, env) do
      nil -> {env, acc}
      full -> {env, add(acc, :refs, full)}
    end
  end

  defp walk({form, _, args}, env, acc) do
    {_env, acc} = walk(form, env, acc)
    {_env, acc} = walk_children(args, env, acc)
    {env, acc}
  end

  defp walk({left, right}, env, acc) do
    {_env, acc} = walk(left, env, acc)
    {_env, acc} = walk(right, env, acc)
    {env, acc}
  end

  defp walk(list, env, acc) when is_list(list), do: walk_children(list, env, acc)

  defp walk(atom, env, acc) when is_atom(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> name ->
        {env, add(acc, :refs, name |> String.split(".") |> Enum.map(&String.to_atom/1))}

      _ ->
        {env, acc}
    end
  end

  defp walk(binary, env, acc) when is_binary(binary) do
    if path_literal?(binary), do: {env, add(acc, :strings, binary)}, else: {env, acc}
  end

  defp walk(_other, env, acc), do: {env, acc}

  defp path_literal?(binary) do
    byte_size(binary) < 200 and Path.extname(binary) != "" and
      not String.contains?(binary, ["\n", " ", "://", "**"]) and
      (String.contains?(binary, "/") or
         (String.ends_with?(binary, [".ex", ".exs"]) and not String.contains?(binary, "*")))
  end

  defp walk_children(args, env, acc) when is_list(args) do
    acc = Enum.reduce(args, acc, fn arg, acc -> arg |> walk(env, acc) |> elem(1) end)
    {env, acc}
  end

  defp walk_children(_args, env, acc), do: {env, acc}

  defp put_alias(env, name, full), do: %{env | aliases: Map.put(env.aliases, name, full)}

  defp nested_name([head | rest] = raw, env) do
    cond do
      not is_atom(head) -> expand_ast({:__aliases__, [], raw}, env) || []
      Map.has_key?(env.aliases, head) -> env.aliases[head] ++ rest
      env.module -> env.module ++ raw
      true -> raw
    end
  end

  defp nest_alias([head | _], %{module: module} = env)
       when is_atom(head) and not is_nil(module) do
    if Map.has_key?(env.aliases, head), do: env, else: put_alias(env, head, module ++ [head])
  end

  defp nest_alias(_raw, env), do: env

  defp expand_ast({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, %{module: module})
       when is_list(module),
       do: module ++ rest

  defp expand_ast({:__aliases__, _, [head | rest] = parts}, env) when is_atom(head) do
    if Enum.all?(rest, &is_atom/1) do
      case Map.fetch(env.aliases, head) do
        {:ok, full} -> full ++ rest
        :error -> parts
      end
    end
  end

  defp expand_ast({:__MODULE__, _, _}, %{module: module}) when is_list(module), do: module

  defp expand_ast(atom, _env) when is_atom(atom) and not is_nil(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> name -> name |> String.split(".") |> Enum.map(&String.to_atom/1)
      _ -> nil
    end
  end

  defp expand_ast(_ast, _env), do: nil

  defp concat_parts(items, env) do
    items
    |> Enum.reduce_while([], fn item, parts ->
      case concat_item(item, env) do
        nil -> {:halt, parts}
        more -> {:cont, parts ++ more}
      end
    end)
  end

  defp concat_item({:sigil_w, _, [{:<<>>, _, [words]}, _]}, _env) when is_binary(words),
    do: words |> String.split() |> Enum.map(&String.to_atom/1)

  defp concat_item(binary, _env) when is_binary(binary),
    do:
      binary |> String.trim_leading("Elixir.") |> String.split(".") |> Enum.map(&String.to_atom/1)

  defp concat_item(atom, env) when is_atom(atom) and not is_nil(atom) and not is_boolean(atom) do
    expand_ast(atom, env) || [atom]
  end

  defp concat_item(ast, env), do: expand_ast(ast, env)

  defmodule Store do
    @moduledoc """
    Recorded passes (`testing/FR-003`, `testing/FR-004`): one empty file per
    passing key, under the git common directory so every worktree shares it.
    """

    def default(root) do
      {dir, 0} = System.cmd("git", ["rev-parse", "--git-common-dir"], cd: root)
      dir |> String.trim() |> Path.expand(root) |> Path.join("axonn-test-passes")
    end

    def record(store, key) do
      File.mkdir_p!(store)
      File.touch!(Path.join(store, key))
    end

    def passed?(store, key), do: File.regular?(Path.join(store, key))

    @doc """
    Records `key` as a file every test of which the run excluded or skipped,
    beside `store`: not a pass, so never a closure miss.
    """
    def record_skip(store, key), do: record(skipped_dir(store), key)

    def skipped?(store, key), do: passed?(skipped_dir(store), key)

    @doc "The whole-file skips beside `store`."
    def skipped_dir(store), do: Path.join(Path.dirname(store), "axonn-test-skipped")

    @doc """
    Records `test`'s last wall time under `tier` (`:machine_global`, `:lane`
    or `:plain`), one file per test and tier beside `store`, so lanes finishing
    together never overwrite each other.
    """
    def record_duration(store, test, tier, ms) do
      dir = durations_dir(store)
      File.mkdir_p!(dir)
      name = :sha256 |> :crypto.hash("#{tier}:#{test}") |> Base.encode16(case: :lower)
      tmp = Path.join(dir, ".#{name}.#{System.unique_integer([:positive])}")
      File.write!(tmp, :erlang.term_to_binary({test, tier, ms}))
      File.rename!(tmp, Path.join(dir, name))
    end

    @doc "`%{test => ms}`, the last recorded wall time of each file under `tier`."
    def durations(store, tier) do
      dir = durations_dir(store)

      case File.ls(dir) do
        {:ok, names} ->
          for name <- names,
              not String.starts_with?(name, "."),
              {:ok, binary} <- [File.read(Path.join(dir, name))],
              {test, ^tier, ms} <- [:erlang.binary_to_term(binary)],
              into: %{},
              do: {test, ms}

        {:error, _} ->
          %{}
      end
    end

    @doc "Records the wall time of each of `file`'s tests, `%{name => ms}`, beside its file time."
    def record_test_durations(store, file, times) when is_map(times),
      do: record_duration(store, file, :tests, times)

    @doc "`%{\"file name\" => ms}`, the last recorded wall time of each test."
    def test_durations(store) do
      for {file, times} <- durations(store, :tests),
          {name, ms} <- times,
          into: %{},
          do: {"#{file} #{name}", ms}
    end

    defp durations_dir(store), do: Path.join(Path.dirname(store), "axonn-test-durations")

    @doc "The failed keys that already have a recorded pass: closure misses."
    def misses(store, failed_keys), do: Enum.filter(failed_keys, &passed?(store, &1))

    @doc "Removes keys recorded more than `days` days ago; returns how many."
    def prune(store, days) do
      cutoff = System.os_time(:second) - days * 86_400

      store
      |> File.ls()
      |> case do
        {:ok, keys} -> keys
        {:error, _} -> []
      end
      |> Enum.filter(fn key ->
        path = Path.join(store, key)

        with {:ok, %File.Stat{mtime: mtime}} <- File.stat(path, time: :posix),
             true <- mtime < cutoff do
          File.rm(path) == :ok
        else
          _ -> false
        end
      end)
      |> length()
    end
  end
end
