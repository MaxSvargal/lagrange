defmodule Gatehouse.PackageSurface.Callers do
  @moduledoc """
  The compiler's call data for compiled packages (`testing/FR-305`): every
  remote call, capture and local call in each module's expanded definitions,
  read from the `debug_info` of the package's `ebin`, so a call through an
  `alias`, an `import`, a `defdelegate` or a macro counts.
  """

  @type where :: :lib | :test
  @type t :: %{
          modules: %{module() => %{package: Path.t(), where: where(), behaviours: [module()]}},
          calls: %{mfa() => MapSet.t(module())}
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

  @doc "The modules and calls of every beam in the `ebin` of each package of `ebins`, a `package => ebin` map."
  @spec read(%{Path.t() => Path.t()}) :: t()
  def read(ebins) do
    ebins
    |> Enum.flat_map(fn {package, ebin} ->
      for beam <- Path.wildcard(Path.join(ebin, "*.beam")), do: {package, beam}
    end)
    |> Task.async_stream(fn {package, beam} -> module(package, beam) end,
      ordered: false,
      timeout: :infinity
    )
    |> Enum.reduce(%{modules: %{}, calls: %{}}, fn
      {:ok, nil}, acc ->
        acc

      {:ok, {module, entry, calls}}, acc ->
        %{
          modules: Map.put(acc.modules, module, entry),
          calls:
            Enum.reduce(calls, acc.calls, fn mfa, calls ->
              Map.update(calls, mfa, MapSet.new([module]), &MapSet.put(&1, module))
            end)
        }
    end)
  end

  defp module(package, beam) do
    case :beam_lib.chunks(String.to_charlist(beam), [:debug_info]) do
      {:ok, {module, [debug_info: {:debug_info_v1, _backend, {:elixir_v1, map, _specs}}]}} ->
        defined = MapSet.new(map.definitions, &elem(&1, 0))

        rel =
          case Path.relative_to(map.file, Path.expand(package)) do
            "/" <> _ -> map.relative_file
            rel -> rel
          end

        entry = %{
          package: package,
          where: if(hd(Path.split(rel)) == "lib", do: :lib, else: :test),
          behaviours: Keyword.get_values(map.attributes, :behaviour)
        }

        calls =
          for {_name, _kind, _meta, clauses} <- map.definitions,
              clause <- clauses,
              mfa <- calls(clause, module, defined),
              uniq: true,
              do: mfa

        {module, entry, calls}

      _other ->
        nil
    end
  end

  defp calls({_meta, args, guards, body}, module, defined) do
    {_ast, acc} = Macro.prewalk([args, guards, body], [], &collect(&1, &2, module, defined))
    acc
  end

  defp collect({:&, _, [{:/, _, [{{:., _, [m, f]}, _, []}, a]}]}, acc, _module, _defined)
       when is_atom(m) and is_atom(f) and is_integer(a),
       do: {:ok, [{m, f, a} | acc]}

  defp collect({:&, _, [{:/, _, [{f, _, ctx}, a]}]}, acc, module, defined)
       when is_atom(f) and is_atom(ctx) and is_integer(a),
       do: {:ok, local(acc, module, defined, f, a)}

  defp collect({{:., _, [m, f]}, _, args} = node, acc, _module, _defined)
       when is_atom(m) and is_atom(f) and is_list(args),
       do: {node, [{m, f, length(args)} | acc]}

  defp collect({f, _, args} = node, acc, module, defined) when is_atom(f) and is_list(args),
    do: {node, local(acc, module, defined, f, length(args))}

  defp collect(node, acc, _module, _defined), do: {node, acc}

  defp local(acc, module, defined, f, a),
    do: if(MapSet.member?(defined, {f, a}), do: [{module, f, a} | acc], else: acc)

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
