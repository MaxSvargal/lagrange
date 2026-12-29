defmodule Gatehouse.PackageSurface.Callers do
  @moduledoc """
  The compiler's call data for compiled packages (`testing/FR-305`): every
  remote call, capture and local call in each module's expanded definitions,
  read from the `debug_info` of the package's `ebin`, so a call through an
  `alias`, an `import`, a `defdelegate` or a macro counts. An Ash builder
  call that names a literal action counts for that action, and a
  `{Module, :name, args}` tuple for the functions it reaches
  (`testing/FR-1256`). The calls form a graph of functions with the line
  of each call (`testing/FR-1257`).
  """

  @type where :: :lib | :test
  @type t :: %{
          modules: %{
            module() => %{
              package: Path.t(),
              where: where(),
              behaviours: [module()],
              file: Path.t()
            }
          },
          calls: %{mfa() => MapSet.t(module())},
          graph: %{
            nodes: MapSet.t(mfa()),
            edges: %{mfa() => MapSet.t(mfa())},
            lines: %{{mfa(), mfa()} => [pos_integer()]}
          },
          actions: %{{module(), atom()} => MapSet.t(mfa())},
          ambiguous: [{mfa(), atom() | nil}]
        }

  @builders [
    {Ash.Changeset, :for_create},
    {Ash.Changeset, :for_update},
    {Ash.Changeset, :for_destroy},
    {Ash.Changeset, :for_action},
    {Ash.Query, :for_read},
    {Ash.ActionInput, :for_action}
  ]
  @chains [Ash.Changeset, Ash.Query, Ash.ActionInput]
  @checks [:can?, :can]

  @doc "The `ebin` directory `package` compiles to, or `nil` when it has none."
  @spec ebin(Path.t()) :: Path.t() | nil
  def ebin(package) do
    app = app(package)
    env = to_string(Mix.env())

    [
      Path.join([Mix.Project.build_path(), "lib", app, "ebin"]),
      Path.join([package, "_build", env, "lib", app, "ebin"])
    ]
    |> Enum.find(&File.dir?/1)
  end

  defp app(package) do
    with {:ok, text} <- File.read(Path.join(package, "mix.exs")),
         [_, app] <- Regex.run(~r/\bapp:\s*:(\w+)/, text) do
      app
    else
      _ -> package |> Path.expand() |> Path.basename()
    end
  end

  @doc """
  The modules and calls of every beam in the `ebin` of each package of `ebins`, a `package => ebin` map.
  With `callees`, `{module, name}` pairs, only the calls that reach one of them.
  """
  @spec read(%{Path.t() => Path.t()}, MapSet.t({module(), atom()}) | nil) :: t()
  def read(ebins, callees \\ nil) do
    read =
      ebins
      |> Enum.flat_map(fn {package, ebin} ->
        for beam <- Path.wildcard(Path.join(ebin, "*.beam")), do: {package, beam}
      end)
      |> Task.async_stream(fn {package, beam} -> module(package, beam, callees) end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.flat_map(fn
        {:ok, nil} -> []
        {:ok, read} -> [read]
      end)

    public =
      for {module, _entry, defs, _found} <- read,
          into: %{},
          do:
            {module,
             for({name, arity, kind} <- defs, kind in [:def, :defmacro], do: {name, arity})}

    found = Enum.flat_map(read, fn {_module, _entry, _defs, found} -> found end)
    graph = graph(read, for(item <- found, edge <- edges(item, public), do: edge))

    %{
      modules: Map.new(read, fn {module, entry, _defs, _found} -> {module, entry} end),
      calls:
        for {{module, _, _}, callees} <- graph.edges, to <- callees, reduce: %{} do
          calls -> Map.update(calls, to, MapSet.new([module]), &MapSet.put(&1, module))
        end,
      graph: graph,
      actions:
        for {:action, from, action} <- found, reduce: %{} do
          actions -> Map.update(actions, action, MapSet.new([from]), &MapSet.put(&1, from))
        end,
      ambiguous: Enum.sort(Enum.uniq(for {:ambiguous, from, action} <- found, do: {from, action}))
    }
  end

  defp graph(read, edges) do
    %{
      nodes:
        for(
          {module, _entry, defs, _found} <- read,
          {name, arity, _kind} <- defs,
          into: MapSet.new(),
          do: {module, name, arity}
        ),
      edges:
        Enum.reduce(edges, %{}, fn {from, to, _line}, acc ->
          Map.update(acc, from, MapSet.new([to]), &MapSet.put(&1, to))
        end),
      lines:
        edges
        |> Enum.reject(fn {_from, _to, line} -> is_nil(line) end)
        |> Enum.group_by(fn {from, to, _line} -> {from, to} end, &elem(&1, 2))
        |> Map.new(fn {edge, lines} -> {edge, lines |> Enum.uniq() |> Enum.sort()} end)
    }
  end

  defp edges({:call, from, to, line}, _public), do: [{from, to, line}]

  defp edges({:tuple, from, {module, name, min}, line}, public) do
    for {^name, arity} <- Map.get(public, module, []),
        min == :any or arity >= min,
        do: {from, {module, name, arity}, line}
  end

  defp edges(_item, _public), do: []

  defp module(package, beam, callees) do
    case :beam_lib.chunks(String.to_charlist(beam), [:debug_info]) do
      {:ok, {module, [debug_info: {:debug_info_v1, _backend, {:elixir_v1, map, _specs}}]}} ->
        rel =
          case Path.relative_to(map.file, Path.expand(package)) do
            "/" <> _ -> map.relative_file
            rel -> rel
          end

        entry = %{
          package: package,
          where: if(hd(Path.split(rel)) == "lib", do: :lib, else: :test),
          behaviours: Keyword.get_values(map.attributes, :behaviour),
          file: rel
        }

        defs =
          for {{name, arity}, kind, _meta, _clauses} <- map.definitions, do: {name, arity, kind}

        found = found(module, map)

        {module, entry, defs,
         if(callees, do: Enum.filter(found, &reaches?(&1, callees)), else: found)}

      _other ->
        nil
    end
  end

  defp reaches?({kind, _from, {module, name, _arity}, _line}, callees)
       when kind in [:call, :tuple],
       do: MapSet.member?(callees, {module, name})

  defp reaches?(_item, _callees), do: false

  @doc "The calls, named tuples and builder actions in the `definitions` of `module`'s debug information."
  @spec found(module(), %{definitions: [tuple()]}) :: [tuple()]
  def found(module, %{definitions: definitions}) do
    defined = MapSet.new(definitions, &elem(&1, 0))

    for {{name, arity}, _kind, _meta, clauses} <- definitions, clause <- clauses, reduce: [] do
      found -> calls(clause, {module, name, arity}, defined, found)
    end
  end

  defp calls({_meta, args, guards, body}, from, defined, found) do
    {_ast, found} = Macro.prewalk([args, guards, body], found, &collect(&1, &2, from, defined))
    found
  end

  defp collect({{:., meta, [Ash, check]}, _, args}, acc, from, _defined)
       when check in @checks and is_list(args),
       do: {:ok, [{:call, from, {Ash, check, length(args)}, meta[:line]} | acc]}

  defp collect({:&, meta, [{:/, _, [{{:., _, [m, f]}, _, []}, a]}]}, acc, from, _defined)
       when is_atom(m) and is_atom(f) and is_integer(a),
       do: {:ok, [{:call, from, {m, f, a}, meta[:line]} | acc]}

  defp collect({:&, meta, [{:/, _, [{f, _, ctx}, a]}]}, acc, from, defined)
       when is_atom(f) and is_atom(ctx) and is_integer(a),
       do: {:ok, local(acc, from, defined, f, a, meta[:line])}

  defp collect({:{}, meta, [m, f, args]} = node, acc, from, _defined)
       when is_atom(m) and m not in [nil, true, false] and is_atom(f) do
    min = if is_list(args), do: length(args), else: :any
    {node, [{:tuple, from, {m, f, min}, meta[:line]} | acc]}
  end

  defp collect({{:., meta, [m, f]}, _, [subject, action | _] = args} = node, acc, from, _defined)
       when {m, f} in @builders do
    call = {:call, from, {m, f, length(args)}, meta[:line]}
    {node, [call, builder(from, subject(subject, %{}), action) | acc]}
  end

  defp collect({{:., meta, [m, f]}, _, args} = node, acc, from, _defined)
       when is_atom(m) and is_atom(f) and is_list(args),
       do: {node, [{:call, from, {m, f, length(args)}, meta[:line]} | acc]}

  defp collect({f, meta, args} = node, acc, from, defined) when is_atom(f) and is_list(args),
    do: {node, local(acc, from, defined, f, length(args), meta[:line])}

  defp collect(node, acc, _from, _defined), do: {node, acc}

  defp local(acc, {module, _, _} = from, defined, f, a, line) do
    if MapSet.member?(defined, {f, a}),
      do: [{:call, from, {module, f, a}, line} | acc],
      else: acc
  end

  defp builder(from, resource, action)
       when is_atom(resource) and not is_nil(resource) and is_atom(action) and
              action not in [nil, true, false],
       do: {:action, from, {resource, action}}

  defp builder(from, _resource, action) when is_atom(action), do: {:ambiguous, from, action}
  defp builder(from, _resource, _action), do: {:ambiguous, from, nil}

  # The resource a builder's subject names: a module literal, a struct
  # literal, or the root of a chain of builder calls the compiler unrolled.
  defp subject(module, _binds) when is_atom(module) do
    if String.starts_with?(Atom.to_string(module), "Elixir."), do: module
  end

  defp subject({:%, _, [module, _fields]}, binds), do: subject(module, binds)

  defp subject({{:., _, [m, _f]}, _, [first | _]}, binds) when m in @chains,
    do: subject(first, binds)

  defp subject({:__block__, _, [_ | _] = exprs}, binds) do
    binds =
      for {:=, _, [{var, _, ctx}, value]} <- exprs,
          is_atom(var) and is_atom(ctx),
          into: binds,
          do: {{var, ctx}, value}

    subject(List.last(exprs), binds)
  end

  defp subject({var, _, ctx}, binds) when is_atom(var) and is_atom(ctx) do
    case Map.pop(binds, {var, ctx}) do
      {nil, _binds} -> nil
      {value, binds} -> subject(value, binds)
    end
  end

  defp subject(_other, _binds), do: nil

  @doc "Whether `name/arity` of `module` implements one of the `behaviours` the module declares."
  @spec callback?(t(), [module()], module(), atom(), non_neg_integer()) :: boolean()
  def callback?(data, behaviours, module, name, arity) do
    declared = get_in(data, [:modules, module, :behaviours]) || []

    Enum.any?(declared, fn behaviour ->
      behaviour in behaviours and implements?(behaviour, name, arity)
    end)
  end

  defp implements?(behaviour, name, arity) do
    if Code.ensure_loaded?(behaviour) and function_exported?(behaviour, :behaviour_info, 1),
      do: {name, arity} in behaviour.behaviour_info(:callbacks),
      else: true
  end
end
