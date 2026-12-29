defmodule Gatehouse.CodeLinks.Definitions do
  @moduledoc """
  The links of one module (`testing/FR-12202`): those of its functions, from
  the definitions in its bytecode and the compiler's events, and those of its
  body, from the events alone. The shape is `Gatehouse.CodeLinks.Record`'s.
  """

  alias Gatehouse.PackageSurface.Callers

  @doc "The debug information in the `Dbgi` chunk of a module, or `nil` when it holds no definitions."
  @spec decode(binary()) :: map() | nil
  def decode(chunk) do
    case :erlang.binary_to_term(chunk) do
      {:debug_info_v1, _backend, {:elixir_v1, map, _specs}} -> map
      _none -> nil
    end
  end

  @doc "The functions, behaviours and finders (`testing/FR-12204`) of `module`."
  @spec module(module(), map()) :: map()
  def module(module, map) do
    %{
      name: module,
      functions:
        Enum.sort(
          for {{name, arity} = function, kind, _, _} <- map.definitions,
              base(function) == function,
              do: {kind, name, arity}
        ),
      behaviours: Keyword.get_values(map.attributes, :behaviour),
      finders: Keyword.get_values(map.attributes, :gatehouse_finder)
    }
  end

  @doc "The links of the functions and of the body of `module`."
  @spec links(module(), map(), [tuple()]) :: [tuple()]
  def links(module, map, events) do
    functions =
      Enum.group_by(map.definitions, &base(elem(&1, 0)), fn {_, _, _, clauses} -> clauses end)

    {inside, body} =
      Enum.split_with(events, fn {{_, {_, from}, _, _, _}, _} ->
        from != :body and is_map_key(functions, base(from))
      end)

    inside = Enum.group_by(inside, fn {{_, {_, from}, _, _, _}, _} -> base(from) end)

    calls =
      for {:call, {_, name, arity}, {to, to_name, to_arity}, line} <- Callers.found(module, map),
          do: {{module, base({name, arity})}, :call, callee({to, {to_name, to_arity}}), line}

    named =
      for {function, clauses} <- functions,
          do: function({module, function}, clauses, Map.get(inside, function, []))

    calls ++ List.flatten(named) ++ body_links(body, {module, :body})
  end

  defp function(from, clauses, events) do
    found =
      for {_meta, args, guards, body} <- Enum.concat(clauses),
          do: walk(body, nil, walk(guards, nil, pattern(args, nil, [])))

    found = Enum.concat(found)
    aliased = for {{_, _, :alias, module, line}, _} <- events, into: %{}, do: {module, line}
    run = for event <- events, link = run(event, from), do: link

    held =
      for {kind, to, line} <- found, kind != :given, do: {from, kind, own(to, from), line}

    given =
      for {:given, module, line} <- found,
          is_map_key(aliased, module),
          do: {from, :name, {module, :all}, line}

    links = run ++ held ++ given
    touched = MapSet.new(links, fn {_, _, {module, _}, _} -> module end)

    links ++
      for {module, line} <- aliased,
          module not in touched,
          do: {from, :name, {module, :all}, line}
  end

  @doc """
  The links of a body, which leaves only events: a module the body writes
  more often on a line than it calls or expands it there is named as a value.
  """
  @spec body_links([tuple()], tuple()) :: [tuple()]
  def body_links(events, from) do
    used =
      for {{_, _, kind, to, line}, count} <- events,
          kind in [:remote_function, :remote_macro, :struct],
          reduce: %{},
          do: (used -> Map.update(used, {target(to), line}, count, &(&1 + count)))

    named =
      for {{_, _, :alias, module, line}, count} <- events,
          count > Map.get(used, {module, line}, 0),
          do: {from, :name, {module, :all}, line}

    named ++ for event <- events, link = run(event, from), do: link
  end

  defp target({module, _function}), do: module
  defp target(module), do: module

  # `def` itself runs this on every function.
  defp run({{_, _, _, {Module, {:compile_definition_attributes, _}}, _}, _}, _from), do: nil

  defp run({{_, _, :struct, module, line}, _}, from), do: {from, :struct, {module, :body}, line}

  defp run({{_, _, kind, to, line}, _}, from)
       when kind in [:remote_macro, :imported_macro, :local_macro],
       do: {from, :macro, callee(to), line}

  defp run({{_, _, kind, to, line}, _}, from)
       when kind in [:remote_function, :imported_function, :local_function],
       do: {from, :call, callee(to), line}

  defp run(_event, _from), do: nil

  defp callee({module, function}), do: {module, base(function)}

  # A function that a later clause overrides keeps its definitions under a name of the compiler's.
  defp base({name, arity} = function) do
    case String.split(Atom.to_string(name), " (overridable ") do
      [name, _] -> {String.to_existing_atom(name), arity}
      _ -> function
    end
  end

  defp walk({:%, meta, [module, {:%{}, _, fields}]}, line, acc) when is_atom(module) do
    line = meta[:line] || line
    fields(fields, line, [{:struct, {module, :body}, line} | acc])
  end

  defp walk({:%{}, meta, fields}, line, acc) when is_list(fields) do
    case List.keyfind(fields, :__struct__, 0) do
      {_, module} when is_atom(module) ->
        walk({:%, meta, [module, {:%{}, [], fields}]}, line, acc)

      _ ->
        walk(fields, meta[:line] || line, acc)
    end
  end

  defp walk({{:., _, [:erlang, :apply]}, meta, [module, name, args]}, line, acc)
       when is_atom(module) and is_atom(name) and is_list(args) do
    line = meta[:line] || line
    walk(args, line, [{:call, {module, {name, length(args)}}, line} | acc])
  end

  defp walk({{:., _, [module, name]}, meta, args}, line, acc)
       when is_atom(module) and is_atom(name) do
    line = meta[:line] || line
    walk(args, line, asked(args, {module, name}, line) ++ acc)
  end

  defp walk({:cond, meta, [[do: clauses]]}, line, acc),
    do: conditions(clauses, meta[:line] || line, acc)

  defp walk({:after, clauses}, line, acc) when is_list(clauses),
    do: conditions(clauses, line, acc)

  defp walk({:rescue, clauses}, line, acc) when is_list(clauses) do
    for {:->, meta, [left, right]} <- clauses, reduce: acc do
      acc ->
        rescued = for module <- rescued(left), do: {:struct, {module, :body}, meta[:line] || line}
        walk(right, line, rescued ++ acc)
    end
  end

  defp walk({operator, meta, [left, right]}, line, acc) when operator in [:->, :=, :<-] do
    line = meta[:line] || line
    walk(right, line, pattern(left, line, acc))
  end

  defp walk({name, meta, args}, line, acc) when is_list(meta) and is_list(args) do
    line = meta[:line] || line
    acc = if is_atom(name), do: asked(args, {nil, name}, line) ++ acc, else: walk(name, line, acc)
    walk(args, line, acc)
  end

  defp walk({name, meta, context}, _line, acc)
       when is_atom(name) and is_list(meta) and is_atom(context),
       do: acc

  defp walk({left, right}, line, acc), do: walk(right, line, walk(left, line, acc))
  defp walk([head | tail], line, acc), do: walk(tail, line, walk(head, line, acc))
  defp walk(node, line, acc) when is_map(node), do: node |> Map.to_list() |> walk(line, acc)

  defp walk(node, line, acc) when is_atom(node),
    do: if(module?(node), do: [{:name, {node, :all}, line} | acc], else: acc)

  defp walk(_node, _line, acc), do: acc

  # A literal query, which a finder answers (`testing/FR-12204`). The end of the
  # name it may give is left out: the link goes to each module of the kind.
  defp asked([[{kind, wanted}, {:named, ending}]], callee, line) when is_binary(ending),
    do: asked([[{kind, wanted}]], callee, line)

  defp asked([[{kind, wanted}]], {module, name}, line)
       when (kind == :behaviour and is_atom(wanted)) or (kind == :exports and is_tuple(wanted)),
       do: [{:find, {module, {name, {kind, wanted}}}, line}]

  defp asked(_args, _callee, _line), do: []

  defp own({nil, asked}, {module, _function}), do: {module, asked}
  defp own(to, _from), do: to

  defp rescued([{:in, _, [_variable, modules]}]), do: modules(modules)
  defp rescued(_any), do: []

  defp conditions(clauses, line, acc) do
    Enum.reduce(clauses, acc, fn
      {:->, _, [left, right]}, acc -> walk(right, line, walk(left, line, acc))
      other, acc -> walk(other, line, acc)
    end)
  end

  # The compiler writes a struct's defaults into the literal, so a module
  # there counts only when the function wrote it.
  defp fields(fields, line, acc) do
    Enum.reduce(fields, acc, fn
      {:__struct__, _module}, acc ->
        acc

      {key, value}, acc when is_atom(key) ->
        if Macro.quoted_literal?(value),
          do: for(module <- modules(value), do: {:given, module, line}) ++ acc,
          else: walk(value, line, acc)

      other, acc ->
        walk(other, line, acc)
    end)
  end

  # A pattern compares and runs nothing: only its structs link.
  defp pattern({:%, meta, [module, fields]}, line, acc) when is_atom(module) do
    line = meta[:line] || line
    pattern(fields, line, [{:struct, {module, :body}, line} | acc])
  end

  defp pattern({:__struct__, module}, line, acc) when is_atom(module),
    do: [{:struct, {module, :body}, line} | acc]

  defp pattern([head | tail], line, acc), do: pattern(tail, line, pattern(head, line, acc))
  defp pattern({left, right}, line, acc), do: pattern(right, line, pattern(left, line, acc))

  defp pattern({name, meta, args}, line, acc) when is_list(meta),
    do: pattern(args, line, pattern(name, line, acc))

  defp pattern(_node, _line, acc), do: acc

  @doc "The module names in `term`."
  @spec modules(term()) :: [module()]
  def modules(term) when is_atom(term), do: if(module?(term), do: [term], else: [])
  def modules([head | tail]), do: modules(head) ++ modules(tail)
  def modules(term) when is_tuple(term), do: term |> Tuple.to_list() |> modules()
  def modules(term) when is_map(term), do: term |> Map.to_list() |> modules()
  def modules(_term), do: []

  defp module?(atom), do: match?("Elixir." <> _, Atom.to_string(atom))
end
