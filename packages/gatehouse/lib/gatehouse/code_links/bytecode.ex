defmodule Gatehouse.CodeLinks.Bytecode do
  @moduledoc """
  The one reader of the definitions in a module's bytecode
  (`testing/FR-12208`): the half of a `Gatehouse.CodeLinks.Record` that needs
  no compiler event, so a package compiled without the tracer is read too.
  """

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

  @doc "The debug information of the module whose bytecode is `beam`, or `nil` when it holds no definitions."
  @spec read(binary()) :: map() | nil
  def read(beam) do
    case chunk(beam) do
      nil -> nil
      chunk -> decode(chunk)
    end
  end

  @doc "The `Dbgi` chunk of the bytecode `beam`, or `nil` without one."
  @spec chunk(binary()) :: binary() | nil
  def chunk(beam) do
    case :beam_lib.chunks(beam, [~c"Dbgi"]) do
      {:ok, {_module, [{~c"Dbgi", chunk}]}} -> chunk
      {:error, :beam_lib, _reason} -> nil
    end
  end

  @doc "The debug information in a `Dbgi` chunk, or `nil` when it holds no definitions."
  @spec decode(binary()) :: map() | nil
  def decode(chunk) do
    case :erlang.binary_to_term(chunk) do
      {:debug_info_v1, _backend, {:elixir_v1, map, _specs}} -> map
      _none -> nil
    end
  end

  @doc """
  What the `definitions` of `module`'s debug information hold, each with the
  function it stands in:

    * `{:call, from, mfa, line}`, a call or a capture;
    * `{:tuple, from, {module, name, min}, line}`, an `{M, :f, args}` tuple, `min` the length of its `args` or `:any`;
    * `{:super, from, mfa, line}`, a call of `super`, and the head of a default argument, which the compiler writes the same way;
    * `{:receive, from}`;
    * `{:literal, from, module}`, a module named as a value;
    * `{:action, from, {resource, action}}` and `{:ambiguous, from, action}`, of an Ash builder;
    * `{:checked, from, found}`, what stands in the arguments of `Ash.can?` or `Ash.can`, which run no action.
  """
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

  defp collect({{:., meta, [Ash, check]}, _, args}, acc, from, defined)
       when check in @checks and is_list(args) do
    {_args, checked} = Macro.prewalk(args, [], &collect(&1, &2, from, defined))
    call = {:call, from, {Ash, check, length(args)}, meta[:line]}
    {:ok, [{:checked, from, checked}, call | acc]}
  end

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

  defp collect({{:., meta, [m, f]}, _, [subject, action | _] = args}, acc, from, _defined)
       when {m, f} in @builders do
    call = {:call, from, {m, f, length(args)}, meta[:line]}
    {args, [call, builder(from, subject(subject, %{}), action) | acc]}
  end

  defp collect({{:., meta, [m, f]}, _, args}, acc, from, _defined)
       when is_atom(m) and is_atom(f) and is_list(args),
       do: {args, [{:call, from, {m, f, length(args)}, meta[:line]} | acc]}

  defp collect({:super, meta, args} = node, acc, {module, _, _} = from, _defined)
       when is_list(args) do
    {_kind, name} = Keyword.fetch!(meta, :super)
    {node, [{:super, from, {module, name, length(args)}, meta[:line]} | acc]}
  end

  defp collect({:receive, _meta, args} = node, acc, from, _defined) when is_list(args),
    do: {node, [{:receive, from} | acc]}

  defp collect({f, meta, args} = node, acc, from, defined) when is_atom(f) and is_list(args),
    do: {node, local(acc, from, defined, f, length(args), meta[:line])}

  defp collect(atom, acc, from, _defined) when is_atom(atom),
    do: {atom, if(module?(atom), do: [{:literal, from, atom} | acc], else: acc)}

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
  defp subject(module, _binds) when is_atom(module), do: if(module?(module), do: module)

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

  defp module?(atom), do: match?("Elixir." <> _, Atom.to_string(atom))
end
