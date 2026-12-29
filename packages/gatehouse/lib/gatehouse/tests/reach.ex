defmodule Gatehouse.Tests.Reach do
  @moduledoc """
  The node graph of `testing/FR-1296`: a test reaches the functions it can
  run, not every function of a module it names.

  A node is `{path, local}`, `local` being `{:fun, module, name}`,
  `{:body, module}`, `{:attr, module, name}`, `{:docs, module}`, `:top` (a
  file's code outside any module) or `:file` (a file read as data, a leaf).
  `{:all, module}` (all of a module) and `{:source, path}` (a file as code)
  join nodes and belong to no file of their own.
  """
  @moduledoc tier: :public

  defstruct root: nil, edges: %{}, mods: %{}, scans: %{}, wiring: %{}

  @defs [:def, :defp, :defmacro, :defmacrop, :defguard, :defguardp, :defn, :defnp]
  @public [:def, :defmacro, :defguard, :defn]
  @docs [:moduledoc, :doc, :typedoc]
  @types [
    :spec,
    :type,
    :typep,
    :opaque,
    :callback,
    :macrocallback,
    :impl,
    :dialyzer,
    :deprecated
  ]
  @hooks [
    :before_compile,
    :after_compile,
    :after_verify,
    :on_load,
    :derive,
    :on_definition,
    :behaviour,
    :compile,
    :enforce_keys,
    :external_resource,
    :fallback_to_any,
    :optional_callbacks,
    :nifs,
    :vsn,
    :file
  ]
  @evals [
    :require_file,
    :eval_file,
    :compile_file,
    :load_file,
    :eval_string,
    :compile_string,
    :eval_quoted,
    :compile_quoted,
    :require,
    :compile
  ]
  @sets [:names, :public, :attrs, :imports, :uses, :ximports, :xuses, :drivers]
  # The forms that build a value and call nothing.
  @data [:{}, :%{}, :<<>>, :"::", :-, :+, :.., :..//, :<>, :++, :|, :fn, :->, :=]

  @doc """
  The scan of one source at `path`: each node's raw references, the modules
  it defines and its protocol implementations, or an unparsed scan whose
  `:top` holds every module name and path literal of the text.
  """
  def parse(source, path) do
    case Code.string_to_quoted(source, emit_warnings: false) do
      {:ok, ast} ->
        st = %{
          node: :top,
          in_def: false,
          quoted: false,
          pattern: false,
          step: nil,
          refs: %{},
          mods: %{},
          impls: [],
          evals: false,
          calls: false,
          asts: %{}
        }

        {_env, st} = stmts(ast, %{module: nil, aliases: %{}, scope: []}, st)

        %{
          path: path,
          unparsed: false,
          refs: st.refs,
          mods: st.mods,
          impls: st.impls,
          evals: st.evals,
          calls: st.calls,
          hashes: hashes(st)
        }

      _ ->
        unparsed(source, path)
    end
  end

  defp unparsed(source, path) do
    split = fn name -> name |> String.split(".") |> Enum.map(&String.to_atom/1) end

    modules =
      for [_, name] <- Regex.scan(~r/\bdef(?:module|protocol)\s+([A-Z][\w.]*)/, source),
          into: %{},
          do: {split.(name), Map.put(entry(), :unparsed, true)}

    values =
      for [name] <- Regex.scan(~r/(?<![\w.:])[A-Z]\w*(?:\.[A-Z]\w*)*/, source),
          uniq: true,
          do: {:value, split.(name)}

    literals =
      for [_, literal] <- Regex.scan(~r/"([^"\s]+)"/, source),
          path_literal?(literal) or dir_literal?(literal),
          uniq: true,
          do: {:lit, literal}

    %{
      path: path,
      unparsed: true,
      refs: %{top: values ++ literals},
      mods: modules,
      impls: [],
      evals: true,
      calls: true,
      hashes: %{top: :crypto.hash(:sha256, source) |> Base.encode16(case: :lower)}
    }
  end

  # Each code node's hash (`testing/FR-1297`): its AST in source order with
  # the metadata stripped, positions kept where the code reads them. Every
  # module has a body and a docs node and every file a top node, so a module
  # or a file that gains one shows a new node.
  defp hashes(st) do
    empty =
      for m <- Map.keys(st.mods),
          local <- [{:body, m}, {:docs, m}],
          into: %{top: []},
          do: {local, []}

    empty
    |> Map.merge(st.asts)
    |> Map.new(fn {local, asts} -> {local, node_hash(Enum.reverse(asts))} end)
  end

  # ⚠️ `:line` and `:column` stay in the hash when the code names `__ENV__`, `__CALLER__`,
  # `__STACKTRACE__` or `Macro.Env`, which read them.
  defp node_hash(asts) do
    keep = if positional?(asts), do: [:line, :column], else: []

    asts
    |> Macro.prewalk(fn
      {form, meta, args} when is_list(meta) -> {form, Keyword.take(meta, keep), args}
      other -> other
    end)
    |> :erlang.term_to_binary([:deterministic])
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  defp positional?(asts) do
    asts
    |> Macro.prewalk(false, fn
      {name, _, ctx} = ast, _found
      when name in [:__ENV__, :__CALLER__, :__STACKTRACE__] and is_atom(ctx) ->
        {ast, true}

      {:__aliases__, _, [:Macro, :Env]} = ast, _found ->
        {ast, true}

      ast, found ->
        {ast, found}
    end)
    |> elem(1)
  end

  @doc """
  The node graph over `input`: `root`, `files` (the listed project files),
  `scans` (`%{path => parse/2}`) and `wiring` (`%{module => [module]}`, the
  ports and configuration edges) and `inert_uses` (the module names whose
  `use` does not drive the module that has it). A file a node evaluates is
  parsed here when `scans` lacks it.
  """
  def graph(%{root: root, scans: scans} = input) do
    listed = MapSet.new(Map.get(input, :files, Map.keys(scans)))
    scans = with_evaluated(root, scans, listed)
    mods = modules(scans, inert(Map.get(input, :inert_uses, [])))

    ctx = %{
      root: Path.expand(root),
      listed: listed,
      mods: mods,
      tasks: task_names(mods),
      scans: scans,
      wiring: Map.get(input, :wiring, %{}),
      imports:
        for(
          {m, mod} <- mods,
          {path, entry} <- mod.paths,
          into: %{},
          do: {{m, path}, imports(mods, entry)}
        )
    }

    edges = ctx |> code_edges() |> module_edges(ctx) |> source_edges(ctx)

    %__MODULE__{
      root: root,
      edges: Map.new(edges, fn {node, out} -> {node, Enum.uniq(out)} end),
      mods: mods,
      scans: scans,
      wiring: ctx.wiring
    }
  end

  defp code_edges(ctx) do
    for {path, scan} <- ctx.scans, {local, refs} <- scan.refs, reduce: %{} do
      acc ->
        out = refs |> Enum.uniq() |> Enum.flat_map(&resolve(&1, owner(local), path, ctx))
        add(acc, {path, local}, out)
    end
  end

  defp module_edges(edges, ctx) do
    impls =
      for {_path, scan} <- ctx.scans, {target, impl} <- scan.impls, reduce: %{} do
        acc -> Map.update(acc, target, [impl], &[impl | &1])
      end

    Enum.reduce(ctx.mods, edges, fn {m, mod}, acc ->
      wired =
        for target <- Map.get(ctx.wiring, m, []),
            node <- resolve({:value, target}, nil, nil, ctx),
            do: node

      extra = wired ++ Enum.map(Map.get(impls, m, []), &{:all, &1})

      Enum.reduce(mod.paths, add(acc, {:all, m}, all_of(m, mod)), fn {path, entry}, acc ->
        body = {path, {:body, m}}
        driven = if entry.driven, do: all_in(m, path, entry), else: []
        acc = Enum.reduce(entry.names, acc, &add(&2, {path, {:fun, m, &1}}, [body]))
        add(acc, body, driven ++ extra ++ sibling(path, ctx.listed))
      end)
    end)
  end

  defp source_edges(edges, ctx) do
    Enum.reduce(ctx.scans, edges, fn {path, scan}, acc ->
      all =
        for m <- Map.keys(scan.mods), node <- all_in(m, path, ctx.mods[m].paths[path]), do: node

      add(acc, {:source, path}, [{path, :top} | all])
    end)
  end

  @doc "The nodes reached from `starts`, the starts included."
  def reach(%__MODULE__{edges: edges}, starts), do: walk_edges(edges, starts, MapSet.new(starts))

  @doc "The files that hold `nodes`."
  def files(nodes), do: nodes |> Enum.flat_map(&file_of/1) |> MapSet.new()

  @doc """
  The files each value of `starts` (`%{key => [node]}`) reaches, the starts
  included, in one pass: `files(reach(graph, nodes))` for each key. Each
  strongly connected component gets one bit set over the files, holding its
  own files and those of every component it reaches.
  """
  def files_from(%__MODULE__{edges: edges}, starts) do
    paths =
      for {from, tos} <- edges,
          node <- [from | tos],
          path <- file_of(node),
          uniq: true,
          do: path

    started = for {_key, nodes} <- starts, node <- nodes, path <- file_of(node), do: path
    paths = Enum.sort(Enum.uniq(paths ++ started))
    index = paths |> Enum.with_index() |> Map.new()
    st = %{edges: edges, index: index, order: %{}, low: %{}, stack: [], next: 0, bits: %{}}

    st =
      for {_key, nodes} <- starts, node <- nodes, reduce: st do
        st -> if is_map_key(st.order, node), do: st, else: connect(node, st)
      end

    paths = List.to_tuple(paths)

    Map.new(starts, fn {key, nodes} ->
      set = Enum.reduce(nodes, 0, &Bitwise.bor(&2, Map.fetch!(st.bits, &1)))
      {key, decode(set, paths)}
    end)
  end

  # Tarjan's walk: a component closes after every component it reaches, so
  # the bit sets of its successors are known when it closes.
  defp connect(v, st) do
    n = st.next

    st = %{
      st
      | order: Map.put(st.order, v, n),
        low: Map.put(st.low, v, n),
        stack: [v | st.stack],
        next: n + 1
    }

    st =
      st.edges
      |> Map.get(v, [])
      |> Enum.reduce(st, fn w, st ->
        cond do
          not is_map_key(st.order, w) ->
            st = connect(w, st)
            %{st | low: Map.update!(st.low, v, &min(&1, st.low[w]))}

          not is_map_key(st.bits, w) ->
            %{st | low: Map.update!(st.low, v, &min(&1, st.order[w]))}

          true ->
            st
        end
      end)

    if st.low[v] == n, do: close(v, st), else: st
  end

  defp close(v, st) do
    {members, [^v | rest]} = Enum.split_while(st.stack, &(&1 != v))
    members = [v | members]
    inside = MapSet.new(members)

    set =
      Enum.reduce(members, 0, fn m, acc ->
        acc =
          Enum.reduce(file_of(m), acc, &Bitwise.bor(&2, Bitwise.bsl(1, st.index[&1])))

        for w <- Map.get(st.edges, m, []), not MapSet.member?(inside, w), reduce: acc do
          acc -> Bitwise.bor(acc, st.bits[w])
        end
      end)

    %{st | stack: rest, bits: Enum.reduce(members, st.bits, &Map.put(&2, &1, set))}
  end

  defp decode(set, paths) do
    size = tuple_size(paths)

    for <<(bit::1 <- <<set::size(size)>>)>>, reduce: {[], size - 1} do
      {acc, i} -> {if(bit == 1, do: [elem(paths, i) | acc], else: acc), i - 1}
    end
    |> elem(0)
    |> MapSet.new()
  end

  @doc "The file a node lives in, or none for `{:all, module}`."
  def file_of({:source, path}), do: [path]
  def file_of({path, _local}) when is_binary(path), do: [path]
  def file_of(_join), do: []

  @doc "The module names a scan references."
  def names(scan) do
    for {_local, refs} <- scan.refs, ref <- refs, parts = named(ref), uniq: true, do: parts
  end

  defp named({kind, parts, _name}) when kind == :call, do: parts
  defp named({kind, parts}) when kind in [:value, :use, :struct], do: parts
  defp named(_ref), do: nil

  @doc "Whether `path` was scanned and failed to parse."
  def unparsed?(%__MODULE__{scans: scans}, path), do: match?(%{unparsed: true}, scans[path])

  defp walk_edges(_edges, [], seen), do: seen

  defp walk_edges(edges, [node | rest], seen) do
    next = edges |> Map.get(node, []) |> Enum.reject(&MapSet.member?(seen, &1))
    walk_edges(edges, next ++ rest, Enum.reduce(next, seen, &MapSet.put(&2, &1)))
  end

  defp add(edges, node, out), do: Map.update(edges, node, out, &(out ++ &1))

  defp owner({:fun, m, _}), do: m
  defp owner({:body, m}), do: m
  defp owner({:attr, m, _}), do: m
  defp owner({:docs, m}), do: m
  defp owner(:top), do: nil

  defp all_of(m, mod),
    do: Enum.flat_map(mod.paths, fn {path, entry} -> all_in(m, path, entry) end)

  defp all_in(m, path, entry) do
    cond do
      entry.unparsed ->
        [{path, :top}]

      entry.driven ->
        [{path, {:body, m}}, {path, {:docs, m}}] ++
          Enum.map(entry.names, &{path, {:fun, m, &1}}) ++
          Enum.map(entry.attrs, &{path, {:attr, m, &1}})

      true ->
        [{path, {:body, m}}, {path, {:docs, m}} | Enum.map(entry.public, &{path, {:fun, m, &1}})]
    end
  end

  defp sibling(path, listed) do
    heex = Path.rootname(path) <> ".html.heex"
    if MapSet.member?(listed, heex), do: [{heex, :file}], else: []
  end

  defp modules(scans, inert) do
    for {path, scan} <- scans, {m, entry} <- scan.mods, reduce: %{} do
      acc ->
        mod = Map.get(acc, m, %{paths: %{}, names: MapSet.new()})
        entry = Map.merge(entry(), entry)
        entry = %{entry | driven: entry.driven or driven_by?(entry.drivers, inert)}

        Map.put(acc, m, %{
          mod
          | paths: Map.put(mod.paths, path, entry),
            names: MapSet.union(mod.names, entry.names)
        })
    end
  end

  # A module-level `use` drives its module unless `inert_uses:` names the used module:
  # such a `use` only annotates.
  defp driven_by?(drivers, inert), do: Enum.any?(drivers, &(not MapSet.member?(inert, &1)))

  defp inert(names),
    do: MapSet.new(names, fn name -> name |> String.split(".") |> Enum.map(&String.to_atom/1) end)

  defp imports(mods, entry) do
    uses = used(mods, MapSet.to_list(entry.uses), MapSet.new())

    uses
    |> Enum.reduce(entry.imports, &MapSet.union(&2, modules_in(mods, &1, :ximports)))
    |> Enum.filter(&Map.has_key?(mods, &1))
  end

  defp modules_in(mods, m, field) do
    mods[m].paths
    |> Map.values()
    |> Enum.map(&Map.fetch!(&1, field))
    |> Enum.reduce(MapSet.new(), &MapSet.union/2)
  end

  defp used(_mods, [], seen), do: seen

  defp used(mods, [u | rest], seen) do
    if MapSet.member?(seen, u) or not Map.has_key?(mods, u),
      do: used(mods, rest, seen),
      else: used(mods, MapSet.to_list(modules_in(mods, u, :xuses)) ++ rest, MapSet.put(seen, u))
  end

  defp funs(mod, m, name) do
    for {path, entry} <- mod.paths, MapSet.member?(entry.names, name), do: {path, {:fun, m, name}}
  end

  defp resolve({:call, parts, name}, _owner, _path, ctx) do
    case ctx.mods do
      %{^parts => mod} ->
        if MapSet.member?(mod.names, name), do: funs(mod, parts, name), else: [{:all, parts}]

      _ ->
        prefix(parts, ctx)
    end
  end

  defp resolve({:value, parts}, _owner, _path, ctx) do
    if Map.has_key?(ctx.mods, parts), do: [{:all, parts}], else: prefix(parts, ctx)
  end

  defp resolve({:use, parts}, _owner, _path, ctx) do
    case ctx.mods do
      %{^parts => mod} -> bodies(mod, parts) ++ funs(mod, parts, :__using__)
      _ -> prefix(parts, ctx)
    end
  end

  defp resolve({:struct, parts}, _owner, _path, ctx) do
    case ctx.mods do
      %{^parts => mod} -> bodies(mod, parts)
      _ -> prefix(parts, ctx)
    end
  end

  defp resolve({:local, _name}, nil, _path, _ctx), do: []

  defp resolve({:local, name}, owner, path, ctx) do
    if MapSet.member?(ctx.mods[owner].paths[path].names, name),
      do: [{path, {:fun, owner, name}}],
      else: Enum.flat_map(ctx.imports[{owner, path}], &funs(ctx.mods[&1], &1, name))
  end

  defp resolve({:attr, _name}, nil, _path, _ctx), do: []

  defp resolve({:attr, name}, owner, path, ctx) do
    if MapSet.member?(ctx.mods[owner].paths[path].attrs, name),
      do: [{path, {:attr, owner, name}}],
      else: []
  end

  defp resolve({:lit, literal}, owner, path, ctx) do
    evaluates = if owner, do: ctx.mods[owner].paths[path].evals, else: ctx.scans[path].evals

    for file <- literal_files(ctx, path, literal) do
      if evaluates and Path.basename(file) != "mix.exs" and code?(ctx.scans[file], ctx),
        do: {:source, file},
        else: {file, :file}
    end
  end

  defp resolve({:task, name}, _owner, _path, ctx) do
    case ctx.tasks do
      %{^name => m} -> [{:all, m}]
      _ -> []
    end
  end

  defp resolve({:step, _step, name}, owner, path, ctx),
    do: resolve({:task, name}, owner, path, ctx)

  # `Gatehouse.CodeLinks.Declared` links these.
  defp resolve({kind, _name}, _owner, _path, _ctx) when kind in [:run, :run_step, :string],
    do: []

  defp resolve({:embed, pattern}, _owner, path, ctx) do
    ctx.root
    |> Path.join(Path.dirname(path))
    |> Path.join(pattern <> ".heex")
    |> Path.wildcard()
    |> Enum.map(&{Path.relative_to(&1, ctx.root), :file})
  end

  # An evaluated file that defines no module and whose calls reach nothing it names is data,
  # a leaf as in the module closure, and its literals and module names are values.
  defp code?(nil, _ctx), do: false

  defp code?(scan, ctx) do
    scan.unparsed or scan.evals or scan.calls or scan.mods != %{} or
      Enum.any?(
        scan.refs[:top] || [],
        &(elem(&1, 0) == :call and resolve(&1, nil, nil, ctx) != [])
      )
  end

  defp bodies(mod, m), do: for({path, _} <- mod.paths, do: {path, {:body, m}})

  defp prefix(parts, ctx) do
    case Enum.find(prefixes(parts), &Map.has_key?(ctx.mods, &1)) do
      nil -> []
      m -> [{:all, m}]
    end
  end

  defp prefixes(parts), do: for(l <- (length(parts) - 1)..2//-1, l >= 2, do: Enum.take(parts, l))

  # ⚠️ A listed file is a regular file, so the file system is asked only for a glob, or when
  # an unlisted file near the code could shadow a listed one at the root.
  defp literal_files(ctx, path, literal) do
    dir = Path.dirname(Path.join(ctx.root, path))
    [near, far] = [Path.expand(literal, dir), Path.expand(literal, ctx.root)]

    if String.contains?(literal, "*") do
      [near, far]
      |> Enum.find_value([], fn full ->
        case full |> wildcard() |> Enum.filter(&File.regular?/1) do
          [] -> nil
          files -> files
        end
      end)
      |> Enum.map(&Path.relative_to(&1, ctx.root))
      |> Enum.filter(&MapSet.member?(ctx.listed, &1))
    else
      [rel_near, rel_far] = Enum.map([near, far], &Path.relative_to(&1, ctx.root))

      cond do
        dir_literal?(literal) -> dir_files(ctx.listed, [rel_near, rel_far])
        MapSet.member?(ctx.listed, rel_near) -> [rel_near]
        near == far or not MapSet.member?(ctx.listed, rel_far) -> []
        File.regular?(near) -> []
        true -> [rel_far]
      end
    end
  end

  defp dir_files(listed, rels) do
    Enum.find_value(rels, [], fn rel ->
      case Enum.filter(listed, &String.starts_with?(&1, rel <> "/")) do
        [] -> nil
        files -> Enum.sort(files)
      end
    end)
  end

  # Whether `binary` names a directory under a `config` directory: a path a test
  # joins a run-time name to reads any file under it (`testing/FR-1592`).
  @doc false
  def dir_literal?(binary) do
    byte_size(binary) < 200 and Path.extname(binary) == "" and
      String.contains?(binary, "/") and
      not String.contains?(binary, ["\n", " ", "://", "*"]) and
      "config" in Path.split(binary)
  end

  defp wildcard(pattern) do
    Path.wildcard(pattern)
  rescue
    ErlangError -> []
  end

  defp with_evaluated(root, scans, listed, fresh \\ nil) do
    ctx = %{root: Path.expand(root), listed: listed}

    missing =
      for {path, scan} <- fresh || scans,
          {local, refs} <- scan.refs,
          evaluates?(scan, local),
          {:lit, literal} <- refs,
          file <- literal_files(ctx, path, literal),
          Path.extname(file) in [".ex", ".exs"],
          not is_map_key(scans, file),
          uniq: true,
          do: file

    case missing do
      [] ->
        scans

      files ->
        parsed =
          Map.new(files, fn file ->
            {file, file |> then(&File.read!(Path.join(root, &1))) |> parse(file)}
          end)

        with_evaluated(root, Map.merge(scans, parsed), listed, parsed)
    end
  end

  @doc false
  def evaluates?(scan, :top), do: scan.evals

  def evaluates?(scan, local) do
    case scan.mods[owner(local)] do
      %{evals: evals} -> evals
      nil -> false
    end
  end

  # The walk. `st.node` is the local node the code at hand belongs to.

  defp ref(st, r), do: %{st | refs: Map.update(st.refs, st.node, [r], &[r | &1])}

  defp keep(st, node, ast), do: %{st | asts: Map.update(st.asts, node, [ast], &[ast | &1])}

  defp stmts({:__block__, _, exprs}, env, st) when is_list(exprs),
    do: Enum.reduce(exprs, {env, st}, fn e, {env, st} -> stmt(e, env, st) end)

  defp stmts(ast, env, st), do: stmt(ast, env, st)

  defp stmt(ast, env, st) do
    if own_node?(ast, env), do: w(ast, env, st), else: w(ast, env, keep(st, st.node, ast))
  end

  defp own_node?({kind, _, [_ | _]}, _env) when kind in [:defmodule, :defprotocol, :defimpl],
    do: true

  defp own_node?({kind, _, [_ | _]}, %{module: m}) when kind in [:defdelegate | @defs],
    do: m != nil

  defp own_node?({:@, _, [{name, _, [_value]}]}, %{module: m}) when is_atom(name), do: m != nil
  defp own_node?(_ast, _env), do: false

  defp do_body(kw, env, st) do
    Enum.reduce(kw, st, fn
      {:do, block}, st -> elem(stmts(block, env, st), 1)
      other, st -> elem(w(other, env, st), 1)
    end)
  end

  defp at(st, node, fun) do
    {node0, in_def} = {st.node, st.in_def}
    st = fun.(%{st | node: node})
    %{st | node: node0, in_def: in_def}
  end

  defp entry do
    %{
      names: MapSet.new(),
      public: MapSet.new(),
      protocol: false,
      driven: false,
      evals: false,
      unparsed: false,
      attrs: MapSet.new(),
      imports: MapSet.new(),
      uses: MapSet.new(),
      ximports: MapSet.new(),
      xuses: MapSet.new(),
      drivers: MapSet.new()
    }
  end

  defp reg(st, m, field, value) do
    e = Map.get(st.mods, m, entry())

    e =
      if field in @sets,
        do: Map.update!(e, field, &MapSet.put(&1, value)),
        else: Map.put(e, field, value)

    %{st | mods: Map.put(st.mods, m, e)}
  end

  defp touch(st, m), do: %{st | mods: Map.put_new(st.mods, m, entry())}

  defp w({:__block__, _, exprs}, env, st) when is_list(exprs) do
    Enum.reduce(exprs, {env, st}, fn e, {env, st} -> w(e, env, st) end)
  end

  defp w({kind, _, [{:__aliases__, _, raw} | args]}, env, st)
       when kind in [:defmodule, :defprotocol] do
    m = nested_name(raw, env)
    body = args |> Enum.filter(&is_list/1) |> Enum.concat()
    outer = nest_alias(raw, env)
    st = touch(st, m)
    st = if kind == :defprotocol, do: reg(st, m, :protocol, true), else: st

    st = at(st, {:body, m}, &do_body(body, %{outer | module: m}, %{&1 | in_def: false}))
    {outer, st}
  end

  defp w({:defimpl, _, [proto | rest]}, env, st) do
    kw = rest |> Enum.filter(&is_list/1) |> Enum.concat()
    p = expand(proto, env)

    targets =
      case Keyword.fetch(kw, :for) do
        {:ok, l} when is_list(l) -> Enum.map(l, &expand(&1, env))
        {:ok, one} -> [expand(one, env)]
        :error -> [env.module]
      end
      |> Enum.reject(&is_nil/1)

    st =
      if p do
        Enum.reduce(targets, st, fn t, st ->
          m = p ++ t
          st = %{touch(st, m) | impls: [{t, m}, {p, m} | st.impls]}

          at(st, {:body, m}, fn st ->
            st = ref(st, {:struct, p})
            do_body(Keyword.drop(kw, [:for]), %{env | module: m}, %{st | in_def: false})
          end)
        end)
      else
        st
      end

    {env, st}
  end

  defp w({kind, _, [head | rest]} = ast, env, %{in_def: false} = st)
       when kind in @defs and env.module != nil do
    name = head_name(head)

    {node, st} =
      if is_atom(name) and name != nil do
        st = reg(st, env.module, :names, name)
        st = if kind in @public, do: reg(st, env.module, :public, name), else: st
        {{:fun, env.module, name}, st}
      else
        {{:body, env.module}, st}
      end

    st =
      at(keep(st, node, ast), node, fn st ->
        elem(w(rest, env, pattern(head_args(head), env, %{st | in_def: true})), 1)
      end)

    {env, st}
  end

  defp w({:defdelegate, _, [head | rest]} = ast, env, %{in_def: false} = st)
       when env.module != nil do
    name = head_name(head)
    kw = rest |> Enum.filter(&is_list/1) |> Enum.concat()
    to = expand(kw[:to], env)
    as = kw[:as] || name

    {node, st} =
      if is_atom(name) and name != nil,
        do:
          {{:fun, env.module, name},
           st |> reg(env.module, :names, name) |> reg(env.module, :public, name)},
        else: {{:body, env.module}, st}

    st = at(keep(st, node, ast), node, fn st -> if to, do: ref(st, {:call, to, as}), else: st end)
    {env, st}
  end

  defp w({:@, _, [{name, _, [value]}]} = ast, env, %{in_def: false} = st)
       when is_atom(name) and env.module != nil do
    m = env.module

    cond do
      name in @docs ->
        {env, at(keep(st, {:docs, m}, ast), {:docs, m}, &elem(w(value, env, &1), 1))}

      name in @types ->
        {env, keep(st, {:docs, m}, ast)}

      name in @hooks ->
        st = if name == :before_compile, do: reg(st, m, :driven, true), else: st
        {_e, st} = w(value, env, keep(st, {:body, m}, ast))
        {env, st}

      true ->
        st = reg(st, m, :attrs, name)
        {env, at(keep(st, {:attr, m, name}, ast), {:attr, m, name}, &elem(w(value, env, &1), 1))}
    end
  end

  defp w({:@, _, [{name, _, ctx}]}, env, st) when is_atom(name) and (is_atom(ctx) or ctx == []),
    do: {env, ref(st, {:attr, name})}

  defp w({:quote, _, args}, env, st) do
    {in_def, quoted} = {st.in_def, st.quoted}
    {_e, st} = w(args, env, %{st | in_def: true, quoted: true})
    {env, %{st | in_def: in_def, quoted: quoted}}
  end

  defp w({directive, _, [{{:., _, [base, :{}]}, _, suffixes} | _]}, env, st)
       when directive in [:alias, :require, :import, :use] do
    case expand(base, env) do
      nil ->
        {env, st}

      base ->
        Enum.reduce(suffixes, {env, st}, fn
          {:__aliases__, _, parts}, {env, st} when is_list(parts) ->
            full = base ++ parts
            {put_alias(env, List.last(parts), full), directive(st, directive, full, env)}

          _, acc ->
            acc
        end)
    end
  end

  defp w({directive, _, [target | rest]}, env, st)
       when directive in [:alias, :require, :import, :use] do
    case expand(target, env) do
      nil ->
        w([target | rest], env, st)

      full ->
        st = directive(st, directive, full, env)
        {_e, st} = if directive == :use, do: w(rest, env, st), else: {env, st}

        case rest do
          [opts] when is_list(opts) and directive in [:alias, :require] ->
            case Keyword.get(opts, :as) do
              {:__aliases__, _, [name]} -> {put_alias(env, name, full), st}
              _ when directive == :alias -> {put_alias(env, List.last(full), full), st}
              _ -> {env, st}
            end

          [] when directive == :alias ->
            {put_alias(env, List.last(full), full), st}

          _ ->
            {env, st}
        end
    end
  end

  defp w({:embed_templates, _, [pattern | _]}, env, st) when is_binary(pattern),
    do: {env, ref(st, {:embed, pattern})}

  defp w({{:., _, [{:__aliases__, _, [:Module]}, :concat]}, _, args}, env, st) do
    parts =
      case args do
        [list] when is_list(list) -> concat_parts(list, env)
        [{:sigil_w, _, _} = s] -> concat_parts([s], env)
        many -> concat_parts(many, env)
      end

    st = if parts == [], do: st, else: ref(st, {:value, parts})
    w(args, env, st)
  end

  defp w({:scope, _, [_ | _] = args}, env, st) do
    case Enum.split(args, -1) do
      {head, [[do: body]]} ->
        {_e, st} = w(head, env, st)
        {_e, st} = w(body, %{env | scope: scope_alias(head, env)}, st)
        {env, st}

      _ ->
        w(args, env, st)
    end
  end

  defp w({:sigil_w, _, [{:<<>>, _, [text]}, _]}, env, st) when is_binary(text) do
    words = String.split(text)
    {env, st} = w(text, env, st)
    {env, Enum.reduce(words, commands(st, words), &string(&2, &1))}
  end

  defp w({:%, _, [target, map]}, env, st) do
    st =
      case expand(target, env) do
        nil -> elem(w(target, env, st), 1)
        full -> ref(st, {:struct, full})
      end

    w(map, env, st)
  end

  defp w({:&, _, [{:/, _, [{name, _, ctx}, _arity]}]}, env, st)
       when is_atom(name) and is_atom(ctx),
       do: {env, ref(st, {:local, name})}

  defp w({op, _, [left, right]}, env, st) when op in [:->, :=, :<-],
    do: {env, elem(w(right, env, pattern(left, env, st)), 1)}

  defp w({name, _, args} = ast, env, %{pattern: true} = st)
       when is_list(args) and name not in [:when | @data],
       do: {env, %{elem(w(ast, env, %{st | pattern: false}), 1) | pattern: true}}

  defp w({{:., _, [target, fname]}, _, args}, env, st) when is_atom(fname) do
    st = call(st, env, if(match?({:__aliases__, _, _}, target), do: args, else: [target | args]))

    st =
      cond do
        not evals?(target, fname, args) -> st
        env.module == nil -> %{st | evals: true}
        true -> reg(st, env.module, :evals, true)
      end

    st =
      if match?({:__aliases__, _, [:Module]}, target) and not st.in_def and env.module != nil,
        do: reg(st, env.module, :driven, true),
        else: st

    st =
      case expand(target, env) do
        nil -> elem(w(target, env, st), 1)
        full when env.scope == [] -> ref(st, {:call, full, fname})
        full -> st |> ref({:call, full, fname}) |> ref({:call, env.scope ++ full, fname})
      end

    st =
      if match?({:step, [name | _]} when is_atom(name), {fname, args}) and
           expand(target, env) == [:Gatehouse, :Steps],
         do: string(st, Atom.to_string(hd(args))),
         else: st

    arguments(args, env, st)
  end

  defp w({:__aliases__, _, _} = node, env, st) do
    case expand(node, env) do
      nil -> {env, st}
      full when env.scope == [] -> {env, ref(st, {:value, full})}
      full -> {env, st |> ref({:value, full}) |> ref({:value, env.scope ++ full})}
    end
  end

  defp w({:__MODULE__, _, ctx}, env, st) when is_atom(ctx) do
    if env.module, do: {env, ref(st, {:value, env.module})}, else: {env, st}
  end

  defp w({name, _, args}, env, st) when is_atom(name) and is_list(args) do
    data? = name in @data or String.starts_with?(Atom.to_string(name), "sigil_")
    st = if data?, do: st, else: call(st, env, args)
    arguments(args, env, ref(st, {:local, name}))
  end

  defp w({form, _, args}, env, st) do
    {_e, st} = w(form, env, st)
    {_e, st} = w(args, env, st)
    {env, st}
  end

  defp w({l, r}, env, st) do
    {_e, st} = w(l, env, st)
    {_e, st} = w(r, env, st)
    {env, st}
  end

  defp w(list, env, st) when is_list(list) do
    {env, Enum.reduce(list, commands(st, list), fn x, st -> elem(w(x, env, st), 1) end)}
  end

  defp w(atom, env, st) when is_atom(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> n ->
        {env, ref(st, {:value, n |> String.split(".") |> Enum.map(&String.to_atom/1)})}

      _ ->
        {env, ref(st, {:local, atom})}
    end
  end

  defp w(bin, env, st) when is_binary(bin) do
    if path_literal?(bin) or dir_literal?(bin),
      do: {env, ref(st, {:lit, bin})},
      else: {env, string(st, bin)}
  end

  defp w(_other, env, st), do: {env, st}

  # The arguments of a call or a literal that declares a gate step, by its literal name and a
  # `run:`, name what that step runs (`testing/FR-12204`).
  defp arguments(args, env, %{step: nil} = st) do
    {env, st} = w(args, env, %{st | step: step_name(args)})
    {env, %{st | step: nil}}
  end

  defp arguments(args, env, st), do: w(args, env, st)

  defp step_name([name, {:mix, [_ | _]}, _opts]), do: literal_name(name)

  defp step_name(args) do
    cond do
      run?(args) -> Enum.find_value(args, &(match?({:name, _}, &1) and literal_name(elem(&1, 1))))
      run?(List.last(args)) -> literal_name(hd(args))
      true -> nil
    end
  end

  defp run?(opts), do: is_list(opts) and Enum.any?(opts, &match?({:run, _}, &1))

  defp literal_name(name) when is_binary(name), do: name
  defp literal_name(name) when is_atom(name) and name != nil, do: Atom.to_string(name)
  defp literal_name(_name), do: nil

  defp string(%{pattern: true} = st, _bin), do: st

  defp string(st, bin) do
    cond do
      not task_name?(bin) -> if words?(bin), do: ref(st, {:string, bin}), else: st
      st.step -> ref(st, {:step, st.step, bin})
      true -> ref(st, {:task, bin})
    end
  end

  defp words?(bin),
    do: byte_size(bin) < 100 and Regex.match?(~r"\A[\w.-]+([ /][\w.-]+){0,4}\z", bin)

  # The task a command line runs, and the steps `gatehouse.step` does.
  defp commands(%{pattern: true} = st, _list), do: st

  defp commands(st, list) do
    case Enum.drop_while(list, &(&1 not in ["mix", "gatehouse.step"])) do
      [command, next | rest] ->
        kind = if command == "mix", do: :run, else: :run_step
        name = first(next)
        st = if name, do: ref(st, {kind, name}), else: st
        commands(st, [next | rest])

      _ ->
        st
    end
  end

  defp first(name) when is_binary(name), do: name
  defp first([head | _]), do: first(head)
  defp first({:|, _, [head, _]}), do: first(head)
  defp first(_ast), do: nil

  # A string a pattern holds is compared, not run, until a call in it takes one.
  defp pattern(ast, env, %{pattern: outer} = st),
    do: %{elem(w(ast, env, %{st | pattern: true}), 1) | pattern: outer}

  # Outside a module a call can run what the file names only when it is handed a name.
  defp call(%{calls: false} = st, %{module: nil}, handed) do
    {_, calls?} = Macro.prewalk(handed, false, &{&1, &2 or name?(&1)})
    %{st | calls: calls?}
  end

  defp call(st, _env, _handed), do: st

  defp name?({:__aliases__, _, _}), do: true
  defp name?({name, _, ctx}) when is_atom(name) and is_atom(ctx), do: name != :_
  defp name?({name, _, _}) when name in [:&, :fn], do: true

  defp name?(bin) when is_binary(bin),
    do:
      path_literal?(bin) or dir_literal?(bin) or (String.contains?(bin, ".") and task_name?(bin))

  defp name?(atom) when is_atom(atom), do: String.starts_with?(Atom.to_string(atom), "Elixir.")
  defp name?(_ast), do: false

  # ⚠️ Outside a module an `import` or a `use` can bring any function into scope, so it
  # reaches all of the module.
  defp directive(st, d, _full, %{module: nil}) when d in [:alias, :require], do: st

  defp directive(st, d, full, %{module: nil}) when d in [:import, :use],
    do: ref(%{st | calls: true}, {:value, full})

  defp directive(st, d, _full, _env) when d in [:alias, :require], do: st

  defp directive(%{quoted: true} = st, :import, full, env),
    do: reg(st, env.module, :ximports, full)

  defp directive(%{quoted: true} = st, :use, full, env),
    do: st |> reg(env.module, :xuses, full) |> ref({:use, full})

  defp directive(st, :import, full, env), do: reg(st, env.module, :imports, full)

  defp directive(st, :use, full, env) do
    st = st |> reg(env.module, :uses, full) |> ref({:use, full})
    if st.in_def, do: st, else: reg(st, env.module, :drivers, full)
  end

  defp evals?({:__aliases__, _, [:Code]}, f, _args), do: f in @evals
  defp evals?({:__aliases__, _, [:Mix, :Task]}, f, _args), do: f in [:run, :rerun]

  defp evals?({:__aliases__, _, [:System]}, :cmd, [cmd | _]) when is_binary(cmd),
    do: cmd in ["mix", "elixir", "iex", "elixirc"]

  defp evals?({:__aliases__, _, [:System]}, :cmd, _args), do: true
  defp evals?(_target, _f, _args), do: false

  defp head_name({:when, _, [h | _]}), do: head_name(h)
  defp head_name({name, _, _}) when is_atom(name), do: name
  defp head_name(_), do: nil

  defp head_args({:when, _, [h | guards]}), do: [head_args(h) | guards]
  defp head_args({_name, _, args}) when is_list(args), do: args
  defp head_args(other), do: other

  defp task_name?(binary),
    do:
      byte_size(binary) < 100 and
        Regex.match?(~r/\A[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*\z/, binary)

  @doc false
  def task_names(mods) do
    for [:Mix, :Tasks | [_ | _] = rest] = m <- Map.keys(mods),
        into: %{},
        do: {Enum.map_join(rest, ".", &Macro.underscore(Atom.to_string(&1))), m}
  end

  defp path_literal?(binary) do
    byte_size(binary) < 200 and Path.extname(binary) != "" and
      not String.contains?(binary, ["\n", " ", "://", "**"]) and
      (String.contains?(binary, "/") or
         (String.ends_with?(binary, [".ex", ".exs"]) and not String.contains?(binary, "*")))
  end

  defp scope_alias(args, env) do
    Enum.reduce(args, env.scope, fn
      {:__aliases__, _, _} = ast, scope -> scope ++ (expand(ast, env) || [])
      opts, scope when is_list(opts) -> scope_option(Keyword.get(opts, :alias), scope, env)
      _arg, scope -> scope
    end)
  end

  defp scope_option(nil, scope, _env), do: scope
  defp scope_option(false, _scope, _env), do: []
  defp scope_option(ast, scope, env), do: scope ++ (expand(ast, env) || [])

  defp put_alias(env, name, full), do: %{env | aliases: Map.put(env.aliases, name, full)}

  defp nested_name([head | rest] = raw, env) do
    cond do
      not is_atom(head) -> expand({:__aliases__, [], raw}, env) || []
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

  defp expand({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, %{module: m}) when is_list(m),
    do: m ++ rest

  defp expand({:__aliases__, _, [head | rest] = parts}, env) when is_atom(head) do
    if Enum.all?(rest, &is_atom/1) do
      case Map.fetch(env.aliases, head) do
        {:ok, full} -> full ++ rest
        :error -> parts
      end
    end
  end

  defp expand({:__MODULE__, _, _}, %{module: m}) when is_list(m), do: m

  defp expand({:unquote, _, [{:__MODULE__, _, ctx}]}, %{module: m})
       when is_list(m) and is_atom(ctx),
       do: m

  defp expand(atom, _env) when is_atom(atom) and not is_nil(atom) do
    case Atom.to_string(atom) do
      "Elixir." <> n -> n |> String.split(".") |> Enum.map(&String.to_atom/1)
      _ -> nil
    end
  end

  defp expand(_ast, _env), do: nil

  defp concat_parts(items, env) do
    Enum.reduce_while(items, [], fn item, parts ->
      case concat_item(item, env) do
        nil -> {:halt, parts}
        more -> {:cont, parts ++ more}
      end
    end)
  end

  defp concat_item({:sigil_w, _, [{:<<>>, _, [words]}, _]}, _env) when is_binary(words),
    do: words |> String.split() |> Enum.map(&String.to_atom/1)

  defp concat_item(b, _env) when is_binary(b),
    do: b |> String.trim_leading("Elixir.") |> String.split(".") |> Enum.map(&String.to_atom/1)

  defp concat_item(a, env) when is_atom(a) and not is_nil(a) and not is_boolean(a),
    do: expand(a, env) || [a]

  defp concat_item(ast, env), do: expand(ast, env)
end
