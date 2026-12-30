defmodule Gatehouse.PackageSurface.Callers do
  @moduledoc """
  The compiler's call data for compiled packages (`testing/FR-305`): every
  remote call, capture and local call of each module in the package's `ebin`,
  as `Gatehouse.CodeLinks.Bytecode` reads it, so a call through an `alias`,
  an `import`, a `defdelegate` or a macro counts. An Ash builder call that
  names a literal action counts for that action, and a `{Module, :name, args}`
  tuple for the functions it reaches (`testing/FR-1256`). The calls form a
  graph of functions with the line of each call (`testing/FR-1257`). A module
  whose bytecode holds no definitions counts for no call and is named on
  standard error.
  """

  alias Gatehouse.CodeLinks.Bytecode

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
    {read, unread} =
      ebins
      |> Enum.flat_map(fn {package, ebin} ->
        for beam <- Path.wildcard(Path.join(ebin, "*.beam")), do: {package, beam}
      end)
      |> Task.async_stream(fn {package, beam} -> module(package, beam, callees) end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, read} -> read end)
      |> Enum.split_with(&is_tuple/1)

    if unread != [],
      do:
        IO.puts(
          :stderr,
          "callers: no compiler data, so no call counted, in #{unread |> Enum.sort() |> Enum.join(", ")}"
        )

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
    case beam |> File.read!() |> Bytecode.read() do
      %{module: module} = map ->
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

        found = Bytecode.found(module, map)

        {module, entry, defs,
         if(callees, do: Enum.filter(found, &reaches?(&1, callees)), else: found)}

      nil ->
        beam |> Path.basename(".beam") |> String.replace_prefix("Elixir.", "")
    end
  end

  defp reaches?({kind, _from, {module, name, _arity}, _line}, callees)
       when kind in [:call, :tuple],
       do: MapSet.member?(callees, {module, name})

  defp reaches?(_item, _callees), do: false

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
