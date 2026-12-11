defmodule Gatehouse.UiReachability.Calls do
  @moduledoc """
  The call graph and the Ash action calls of a product's bytecode, read from
  each module's `debug_info` (`verification/FR-9162`). A node is
  `{module, function, arity}`; an edge is a local or remote call, a capture
  or an `{M, :f, args}` tuple; a module literal in a function is kept apart.
  The walk does not enter `Ash.can?/2` and `Ash.can/2`: a permission check
  runs no action.
  """
  @moduledoc tier: :internal
  @compile {:no_warn_undefined, [Ash.Domain.Info, Ash.Resource.Info]}

  @builders %{
    Ash.Changeset => [:for_create, :for_update, :for_destroy, :for_action],
    Ash.Query => [:for_read],
    Ash.ActionInput => [:for_action],
    AshPhoenix.Form => [:for_create, :for_update, :for_destroy, :for_read, :for_action]
  }
  @writes [:create, :create!, :update, :update!, :destroy, :destroy!]
  @reads [:read, :read!, :read_one, :read_one!, :read_first, :read_first!] ++
           [:get, :get!, :count, :count!, :exists, :exists?, :stream!]
  @bulk_changes [:bulk_update, :bulk_update!, :bulk_destroy, :bulk_destroy!]
  @bulk_creates [:bulk_create, :bulk_create!]

  defguardp is_permission_check(target, name) when target == Ash and name in [:can?, :can]

  @doc "`[{module, bytecode}]` of the `.beam` files of `dir`."
  def ebin_beams(dir) do
    for path <- Path.wildcard(Path.join(dir, "*.beam")),
        binary = File.read!(path),
        {:ok, {module, []}} <- [:beam_lib.chunks(binary, [])],
        do: {module, binary}
  end

  @doc """
  `%{definitions: %{module => definitions}, files: %{module => relative file},
  findings: [...]}` of `beams`; a module without `debug_info` is a finding.
  """
  def read(beams) do
    Enum.reduce(beams, %{definitions: %{}, files: %{}, findings: []}, fn {module, binary}, acc ->
      case debug_data(binary) do
        {:ok, data} ->
          %{
            acc
            | definitions: Map.put(acc.definitions, module, data.definitions),
              files: Map.put(acc.files, module, data.relative_file)
          }

        :error ->
          %{acc | findings: acc.findings ++ [no_debug_info(module)]}
      end
    end)
  end

  @doc "`%{edges: %{node => set}, modules: %{node => set}}` of the definitions."
  def graph(definitions) do
    arities = arities(definitions)

    scanned =
      for {module, functions} <- definitions,
          {{name, arity}, _kind, _meta, clauses} <- functions,
          into: %{},
          do: {{module, name, arity}, scan(module, clauses, arities)}

    %{
      edges: Map.new(scanned, fn {node, found} -> {node, found.edges} end),
      modules: Map.new(scanned, fn {node, found} -> {node, found.modules} end)
    }
  end

  @doc """
  The action calls by node, `%{calls: %{node => set of {resource, action}},
  ambiguous: [{node, name}]}`. A code interface function is a call of its
  action; a name several resources share, or held in a variable (`nil`), is
  ambiguous and counts for none.
  """
  def actions(definitions, domains) do
    interfaces = interfaces(domains)
    index = action_index(domains)

    found =
      for {module, functions} <- definitions,
          {{name, arity}, _kind, _meta, clauses} <- functions,
          reduce: %{calls: %{}, ambiguous: []} do
        acc ->
          node = {module, name, arity}

          case Map.get(interfaces, {module, Atom.to_string(name)}) do
            nil -> scan_actions(node, clauses, index, acc)
            :no_call -> acc
            call -> add_calls(acc, node, [call])
          end
      end

    %{found | ambiguous: found.ambiguous |> Enum.uniq() |> Enum.sort()}
  end

  # A domain's `Ash.*` wrappers take the action as a parameter, and `can_*` and `*_to_*` run nothing.
  defp interfaces(domains) do
    wrappers =
      for domain <- domains,
          function <- @writes ++ @reads ++ @bulk_changes ++ @bulk_creates,
          into: %{},
          do: {{domain, Atom.to_string(function)}, :no_call}

    for domain <- domains,
        reference <- Ash.Domain.Info.resource_references(domain),
        {module, definitions} <- [
          {domain, reference.definitions},
          {reference.resource, Ash.Resource.Info.interfaces(reference.resource)}
        ],
        %{__struct__: Ash.Resource.Interface} = interface <- definitions,
        reduce: wrappers do
      acc -> Map.merge(acc, interface_functions(module, reference.resource, interface))
    end
  end

  defp interface_functions(module, resource, interface) do
    name = Atom.to_string(interface.name)
    base = String.trim_trailing(name, "?")
    call = {resource, interface.action || interface.name}

    no_call =
      for function <-
            ["can_#{base}", "can_#{base}?"] ++
              Enum.map(~w(changeset query input), &"#{&1}_to_#{name}"),
          into: %{},
          do: {{module, function}, :no_call}

    for function <- [name, base, "#{base}!"],
        into: no_call,
        do: {{module, function}, call}
  end

  defp action_index(domains) do
    for domain <- domains,
        resource <- Ash.Domain.Info.resources(domain),
        action <- Ash.Resource.Info.actions(resource),
        reduce: %{resources: MapSet.new(), names: %{}} do
      acc ->
        %{
          resources: MapSet.put(acc.resources, resource),
          names: Map.update(acc.names, action.name, [resource], &Enum.uniq([resource | &1]))
        }
    end
  end

  defp scan_actions(node, clauses, index, acc) do
    Enum.reduce(clauses, acc, fn {_meta, args, guards, body}, acc ->
      clause_index = Map.put(index, :bound, bound_structs([args, guards, body]))

      {_, acc} =
        Macro.prewalk([args, guards, body], acc, &visit_action(&1, &2, node, clause_index))

      acc
    end)
  end

  defp visit_action({{:., _, [target, name]}, _, _args}, acc, _node, _index)
       when is_permission_check(target, name),
       do: {nil, acc}

  defp visit_action({{:., _, [target, name]}, _, args} = call, acc, node, index)
       when is_atom(target) and is_atom(name) and is_list(args),
       do: {call, target |> action_call(name, args) |> record_call(acc, node, index)}

  defp visit_action(other, acc, _node, _index), do: {other, acc}

  defp action_call(Ash, name, [_inputs, resource, action | _]) when name in @bulk_creates,
    do: {:named, resource, action}

  defp action_call(Ash, name, [subject, action | _]) when name in @bulk_changes,
    do: {:named, subject, action}

  defp action_call(Ash, name, [subject | rest]) when name in @writes or name in @reads do
    case {action_option(List.last(rest)), name in @reads} do
      {{:ok, action}, _read?} -> {:named, subject, action}
      {:error, true} -> {:primary_read, subject}
      {:error, false} -> nil
    end
  end

  defp action_call(module, name, [subject, action | _]) do
    if name in Map.get(@builders, module, []), do: {:named, subject, action}
  end

  defp action_call(_module, _name, _args), do: nil

  defp action_option(options) when is_list(options) do
    Enum.find_value(options, :error, fn
      {:action, action} -> {:ok, action}
      {:|, _, [{:action, action}, _tail]} -> {:ok, action}
      _other -> nil
    end)
  end

  defp action_option(_options), do: :error

  defp record_call(nil, acc, _node, _index), do: acc

  defp record_call({:named, _subject, action}, acc, node, _index) when not is_atom(action),
    do: add_ambiguous(acc, node, nil)

  defp record_call({:named, subject, action}, acc, node, index) do
    candidates = Map.get(index.names, action, [])

    case {subject |> chain() |> List.last() |> root(index.bound), candidates} do
      {{:resource, resource}, _} ->
        if resource in candidates, do: add_calls(acc, node, [{resource, action}]), else: acc

      {:unknown, []} ->
        acc

      {:unknown, [resource]} ->
        add_calls(acc, node, [{resource, action}])

      {:unknown, _several} ->
        add_ambiguous(acc, node, action)
    end
  end

  defp record_call({:primary_read, subject}, acc, node, index) do
    links = chain(subject)

    with false <- Enum.any?(links, &match?({{:., _, [Ash.Query, :for_read]}, _, _}, &1)),
         {:resource, resource} <- links |> List.last() |> root(index.bound),
         true <- resource in index.resources,
         %{name: action} <- Ash.Resource.Info.primary_action(resource, :read) do
      add_calls(acc, node, [{resource, action}])
    else
      _not_primary_read -> acc
    end
  end

  defp chain({{:., _, [_target, _name]}, _, [first | _]} = call), do: [call | chain(first)]
  defp chain({:__block__, _, [_ | _] = expressions}), do: chain(List.last(expressions))
  defp chain(other), do: [other]

  defp root({:%, _, [module, _fields]}, _bound) when is_atom(module), do: root(module, %{})

  defp root(module, _bound) when is_atom(module) do
    if Code.ensure_loaded?(module) and Ash.Resource.Info.resource?(module),
      do: {:resource, module},
      else: :unknown
  end

  defp root({name, meta, context}, bound) when is_atom(name) and is_atom(context) do
    case Map.get(bound, {name, meta[:version], context}) do
      nil -> :unknown
      module -> root(module, %{})
    end
  end

  defp root(_other, _bound), do: :unknown

  # A variable bound to one struct in a clause (`%Mod{} = var`) names its resource.
  defp bound_structs(clause) do
    {_, bound} =
      Macro.prewalk(clause, %{}, fn
        {:=, _, [left, right]} = node, bound -> {node, bind_struct(bound, left, right)}
        node, bound -> {node, bound}
      end)

    for {key, [module]} <- bound, into: %{}, do: {key, module}
  end

  defp bind_struct(bound, {:%, _, [module, _fields]}, {name, meta, context})
       when is_atom(module) and is_atom(name) and is_atom(context),
       do: Map.update(bound, {name, meta[:version], context}, [module], &Enum.uniq([module | &1]))

  defp bind_struct(bound, {name, _, context} = variable, {:%, _, _} = struct)
       when is_atom(name) and is_atom(context),
       do: bind_struct(bound, struct, variable)

  defp bind_struct(bound, _left, _right), do: bound

  defp add_calls(acc, node, calls),
    do: update_in(acc.calls[node], &Enum.into(calls, &1 || MapSet.new()))

  defp add_ambiguous(acc, node, action), do: %{acc | ambiguous: [{node, action} | acc.ambiguous]}

  defp debug_data(binary) do
    with {:ok, {module, [debug_info: {:debug_info_v1, backend, data}]}} <-
           :beam_lib.chunks(binary, [:debug_info]),
         {:ok, %{definitions: _} = map} <- backend.debug_info(:elixir_v1, module, data, []) do
      {:ok, map}
    else
      _no_data -> :error
    end
  end

  defp no_debug_info(module) do
    target = inspect(module)

    %{
      code: :no_debug_info,
      target: target,
      file: nil,
      line: nil,
      message:
        "#{target} - its bytecode has no debug_info, so the walk cannot read it. Compile it with debug_info"
    }
  end

  defp arities(definitions) do
    for {module, functions} <- definitions, {{name, arity}, _, _, _} <- functions, reduce: %{} do
      acc -> Map.update(acc, {module, name}, [arity], &[arity | &1])
    end
  end

  defp scan(module, clauses, arities) do
    empty = %{edges: MapSet.new(), modules: MapSet.new()}

    Enum.reduce(clauses, empty, fn {_meta, args, guards, body}, acc ->
      {_, acc} = Macro.prewalk([args, guards, body], acc, &visit(&1, &2, module, arities))
      acc
    end)
  end

  defp visit({{:., _, [target, name]}, _, _args}, acc, _module, _arities)
       when is_permission_check(target, name),
       do: {nil, acc}

  defp visit(
         {:&, _, [{:/, _, [{{:., _, [target, name]}, _, []}, arity]}]},
         acc,
         _module,
         _arities
       )
       when is_atom(target) and is_atom(name) and is_integer(arity),
       do: {nil, add_edge(acc, {target, name, arity})}

  defp visit({:&, _, [{:/, _, [{name, _, context}, arity]}]}, acc, module, _arities)
       when is_atom(name) and is_atom(context) and is_integer(arity),
       do: {nil, add_edge(acc, {module, name, arity})}

  defp visit({{:., _, [target, name]}, _, args}, acc, _module, _arities)
       when is_atom(target) and is_atom(name) and is_list(args),
       do: {args, add_edge(acc, {target, name, length(args)})}

  # The caller of `{M, :f, args}` appends its own arguments, so every arity from `length(args)` up is a target.
  defp visit({:{}, _, [target, name, args]} = node, acc, _module, arities)
       when is_atom(target) and is_atom(name) do
    targets =
      for arity <- Map.get(arities, {target, name}, []),
          not is_list(args) or arity >= length(args),
          do: {target, name, arity}

    {node, Enum.reduce(targets, acc, &add_edge(&2, &1))}
  end

  defp visit({:super, meta, args} = node, acc, module, _arities) when is_list(args) do
    {_kind, name} = Keyword.fetch!(meta, :super)
    {node, add_edge(acc, {module, name, length(args)})}
  end

  defp visit({name, _, args} = node, acc, module, arities) when is_atom(name) and is_list(args) do
    arity = length(args)

    if arity in Map.get(arities, {module, name}, []),
      do: {node, add_edge(acc, {module, name, arity})},
      else: {node, acc}
  end

  defp visit(atom, acc, _module, _arities) when is_atom(atom) do
    if atom |> Atom.to_string() |> String.starts_with?("Elixir."),
      do: {atom, %{acc | modules: MapSet.put(acc.modules, atom)}},
      else: {atom, acc}
  end

  defp visit(node, acc, _module, _arities), do: {node, acc}

  defp add_edge(acc, edge), do: %{acc | edges: MapSet.put(acc.edges, edge)}
end
