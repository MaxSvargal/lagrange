defmodule Gatehouse.CodeLinks.Graph do
  @moduledoc """
  The links between the nodes of `testing/FR-1296`, each with its sources
  (`testing/FR-12203`): those between code from the compiler's records, those
  to attributes, docs and files from the text, and those only a declaration or a
  string gives from `Gatehouse.CodeLinks.Declared`. A file with no record has
  its module closure of `testing/FR-001`, and a place no link can follow is
  listed (`testing/FR-12205`). All of a module is `{path, {:all, module}}`,
  one node for each file that defines it.
  """

  alias Gatehouse.CodeLinks.Declared
  alias Gatehouse.CodeLinks.Rules
  alias Gatehouse.CodeLinks.Unresolved
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Reach
  alias Gatehouse.Tests.Settings

  defstruct links: %{}, unrecorded: MapSet.new(), unresolved: []

  @type source :: :compiler | :config | :declared | :module | :recorded | :source
  @type t :: %__MODULE__{
          links: %{tuple() => %{tuple() => [source()]}},
          unrecorded: MapSet.t(Path.t()),
          unresolved: [String.t()]
        }

  # What defining a function or a module runs: none of it uses a value the body names.
  @inert [
    Kernel,
    Kernel.LexicalTracker,
    Kernel.Typespec,
    Kernel.Utils,
    Module,
    :elixir_def,
    :elixir_module,
    :elixir_quote,
    :elixir_utils,
    :erlang
  ]

  @doc """
  The graph over the scans of the node closure `closure`, whose edges are the
  module closure's, and the `records` of its files and projects, by path.
  `given` are links from elsewhere, `{from, to, source}` in the terms of a
  record, where `{:source, path}` is a file and a module can be its name as text.
  """
  @spec build(%Closure.Graph{}, map(), [tuple()]) :: t()
  def build(%{reach: reach, root: root} = closure, records, given) do
    projects = Map.take(records, for({project, _tests} <- tested(closure), do: project))
    code = Map.drop(records, Map.keys(projects))
    bare = Map.drop(reach.scans, Map.keys(records))
    places = places(reach, code, bare)
    finders = Declared.finders(code)
    inert_uses = closure.settings.inert_uses
    sources = Map.new(Rules.all(), &{&1.name, &1.source})

    # ⚠️ In tasks of whole chunks, for each copies `places`. Here each garbage
    # collection would walk every scan and record as well.
    # Each chunk's links go into the map as they come, for a list of all is many times the map.
    {links, unresolved} =
      code
      |> Enum.map(fn {path, record} -> {{path, record}, reach.scans[path].values} end)
      |> Enum.chunk_every(200)
      |> Task.async_stream(
        fn chunk ->
          {chunk |> Enum.flat_map(&recorded(&1, places, inert_uses)) |> Enum.uniq(),
           Enum.flat_map(chunk, &Unresolved.places(elem(&1, 0), finders, root))}
        end,
        ordered: false,
        timeout: :infinity
      )
      |> Enum.reduce({%{}, []}, fn {:ok, {found, unresolved}}, {links, all} ->
        {derived({:code, found}, links, sources), unresolved ++ all}
      end)

    found =
      for {from, path, module} <- Declared.found(code, finders),
          node <- code_node(from, path),
          to <- nodes({module, :all}, nil, places),
          do: {node, to}

    strings =
      for {rule, node, to} <- Declared.strings(closure),
          to <- if(is_list(elem(to, 0)), do: nodes(to, nil, places), else: [to]),
          do: {rule, [{node, to}]}

    rules =
      [
        no_record: Enum.flat_map(bare, &unrecorded(&1, places)) ++ widened(bare, closure.edges),
        text: for({from, tos} <- reach.edges, to <- tos, do: {from, to}),
        port: ports(reach, places),
        configured: configured(closure, projects, places),
        finder: found
      ] ++ strings

    # A tree with no record at all has the links of the module closure alone.
    rules = if code == %{}, do: Keyword.take(rules, [:no_record]), else: rules
    links = Enum.reduce(rules, links, &derived(&1, &2, sources))
    named = for {parts, _paths} <- places, into: %{}, do: {name(parts), parts}

    recorded =
      for {from, {module, what}, source} <- given,
          node <- nodes(from, nil, places),
          to <- nodes({Map.get(named, module, module), what}, elem(node, 0), places),
          do: {node, to, source}

    %__MODULE__{
      links: Enum.reduce(recorded, links, &add/2),
      unrecorded: bare |> Map.keys() |> MapSet.new(),
      unresolved: for({path, line, what} <- Enum.sort(unresolved), do: "#{path}:#{line}: #{what}")
    }
  end

  # `links` with those a rule found, of the source the rule has.
  defp derived({rule, found}, links, sources) do
    source = Map.fetch!(sources, rule)
    Enum.reduce(found, links, fn {from, to}, links -> add({from, to, source}, links) end)
  end

  defp add({same, same, _source}, links), do: links

  defp add({from, to, source}, links) do
    tos = Map.get(links, from, %{})
    sources = Map.get(tos, to, [])

    if source in sources,
      do: links,
      else: Map.put(links, from, Map.put(tos, to, Enum.sort([source | sources])))
  end

  # Which file defines each module and its functions, by the record where there is one.
  defp places(reach, code, bare) do
    recorded =
      for {path, record} <- code, module <- record.modules do
        names = for {kind, name, _arity} <- module.functions, do: {name, kind}
        public = for {name, kind} <- names, kind in [:def, :defmacro], do: name
        {parts(module.name), path, Keyword.keys(names), public}
      end

    scanned =
      for {parts, module} <- reach.mods,
          {path, entry} <- module.paths,
          is_map_key(bare, path),
          do: {parts, path, entry.names, entry.public}

    for {parts, path, names, public} <- recorded ++ scanned, reduce: %{} do
      places ->
        place = %{names: MapSet.new(names), public: MapSet.new(public)}
        Map.update(places, parts, %{path => place}, &Map.put(&1, path, place))
    end
  end

  @doc "The name of the module `parts` holds, as text."
  @spec name([atom()]) :: String.t()
  def name(parts), do: parts |> Enum.join(".") |> String.replace_prefix("Elixir.", "")

  defp parts(known) when not is_atom(known), do: List.wrap(known)

  # A module no text of the repository names keeps its whole name as one part.
  defp parts(module) do
    case Atom.to_string(module) do
      "Elixir." <> name -> name |> String.split(".") |> Enum.map(&String.to_existing_atom/1)
      _ -> [module]
    end
  rescue
    ArgumentError -> [module]
  end

  # The nodes of `{module, what}`: in the file `here` when it defines the module, else in each that does.
  defp nodes({:source, path} = node, _here, _places) when is_binary(path), do: [node]
  defp nodes({module, what}, here, places), do: located(parts(module), what, here, places)

  defp located(parts, what, here, places) do
    defining = Map.get(places, parts, %{})
    paths = if is_map_key(defining, here), do: [here], else: Map.keys(defining)
    for path <- paths, do: {path, local(what, parts, defining[path].names)}
  end

  defp local(what, parts, _names) when what in [:all, :body], do: {what, parts}

  defp local({name, _arity}, parts, names) do
    cond do
      MapSet.member?(names, name) -> {:fun, parts, name}
      name in [:__info__, :__struct__, :behaviour_info, :module_info] -> {:body, parts}
      true -> {:all, parts}
    end
  end

  defp recorded({{path, record}, values}, places, inert_uses) do
    values = Enum.group_by(values, &elem(&1, 0))

    links =
      for {from, kind, to, line} <- record.links,
          uniq: true,
          do: {value(from, line, values), kind, to}

    driven =
      for {{module, :body}, kind, {to, _}} <- links,
          kind in [:call, :macro],
          to not in @inert and inspect(to) not in inert_uses,
          into: MapSet.new(),
          do: module

    links =
      for {from, kind, to} <- links,
          kind != :find,
          from <- from(from, kind, driven),
          node <- code_node(from, path),
          to <- nodes(to, path, places),
          do: {node, to}

    links ++
      Enum.flat_map(record.modules, &inside(&1, path, places)) ++
      [{{:source, path}, {path, :top}}]
  end

  # What a body runs on the lines of an attribute's value belongs to the attribute.
  defp value({module, :body} = from, line, values)
       when module != nil and line != nil and values != %{} do
    values
    |> Map.get(parts(module), [])
    |> Enum.find_value(from, fn {_owner, name, first..last//_} ->
      if first <= line and line <= last, do: {module, {:attr, name}}
    end)
  end

  defp value(from, _line, _values), do: from

  # `__impl__/1` names the protocol and the type and runs neither.
  defp from({_module, {:__impl__, 1}}, _kind, _driven), do: []
  defp from({:application, _app}, _kind, _driven), do: []

  # A driven body can read any attribute, and any other reaches a value's names through what reads it.
  defp from({module, {:attr, name}}, kind, driven) do
    cond do
      module in driven -> from({module, :body}, kind, driven)
      kind == :name -> [{module, :all}]
      true -> [{module, {:attr, name}}]
    end
  end

  # D3: a module a body names is linked when the body can use it, or with all of the module.
  defp from({module, :body}, :name, driven) when module != nil do
    if module in driven, do: [{module, :body}, {module, :all}], else: [{module, :all}]
  end

  defp from(from, _kind, _driven), do: [from]

  defp code_node({nil, :body}, path), do: [{path, :top}]
  defp code_node({module, what}, path) when is_atom(what), do: [{path, {what, parts(module)}}]

  defp code_node({module, {:attr, name}}, path) when is_atom(name),
    do: [{path, {:attr, parts(module), name}}]

  defp code_node({module, {name, _}}, path), do: [{path, {:fun, parts(module), name}}]

  defp inside(%{name: name} = module, path, places) do
    parts = parts(name)
    %{names: names, public: public} = places[parts][path]
    [body, all] = [{path, {:body, parts}}, {path, {:all, parts}}]

    for(name <- names, do: {{path, {:fun, parts, name}}, body}) ++
      for(name <- names, do: {{:source, path}, {path, {:fun, parts, name}}}) ++
      for(name <- public, do: {all, {path, {:fun, parts, name}}}) ++
      for(from <- implemented(module, names, places), do: {from, all}) ++
      [{all, body}, {{:source, path}, all}]
  end

  # A protocol's implementation hangs on the body of the type it is for, or on
  # the protocol's when the type is of another repository.
  defp implemented(%{name: name, behaviours: behaviours}, names, places) do
    with true <- :__impl__ in names,
         protocol when protocol != nil <-
           Enum.find(behaviours, &String.starts_with?("#{name}", "#{&1}.")) do
      type = name |> parts() |> Enum.drop(length(parts(protocol)))
      with [] <- located(type, :body, nil, places), do: nodes({protocol, :body}, nil, places)
    else
      _ -> []
    end
  end

  # The module links of `testing/FR-001`: all of the file, and all of each module it names.
  defp unrecorded({path, scan}, places) do
    defined =
      for parts <- Map.keys(scan.mods),
          %{^path => place} <- [places[parts]],
          local <- [{:all, parts}, {:body, parts} | Enum.map(place.names, &{:fun, parts, &1})],
          do: local

    own = for local <- defined ++ Map.keys(scan.refs) ++ Map.keys(scan.hashes), do: {path, local}

    named =
      for parts <- Reach.names(scan),
          known = known(parts, places),
          do: Enum.map(located(known, :all, path, places), &{{:source, path}, &1})

    implemented =
      for {target, impl} <- implementations(scan, places),
          from <- located(target, :body, path, places),
          do: {from, {path, {:all, impl}}}

    Enum.flat_map(own, &[{&1, {:source, path}}, {{:source, path}, &1}]) ++
      Enum.concat(named) ++ implemented
  end

  # Each implementation by the type it is for, or by the protocol when the type
  # is of another repository.
  defp implementations(scan, places) do
    for {target, impl} <- scan.impls,
        not (List.starts_with?(impl, target) and
               is_map_key(places, Enum.drop(impl, length(target)))),
        do: {target, impl}
  end

  # The module closure of each file with no record: `{:module, path}` is a file in one.
  defp widened(bare, edges) do
    paths = Map.keys(bare)

    for(path <- paths, do: {{:source, path}, {:module, path}}) ++
      for path <- Reach.reach(%Reach{edges: edges}, paths),
          to <- [{path, :file} | Enum.map(Map.get(edges, path, []), &{:module, &1})],
          do: {{:module, path}, to}
  end

  # The module `parts` names, or the longest prefix the repository defines.
  defp known(parts, places) do
    shorter = for length <- (length(parts) - 1)..2//-1, do: Enum.take(parts, length)
    Enum.find([parts | shorter], &is_map_key(places, &1))
  end

  defp ports(reach, places) do
    for {port, targets} <- reach.wiring,
        from <- located(port, :body, nil, places),
        target <- targets,
        known = known(target, places),
        to <- located(known, :all, nil, places),
        do: {from, to}
  end

  # The modules a configuration names, for each test of its project.
  defp configured(closure, projects, places) do
    named =
      for {file, record} <- projects,
          {{:application, _}, :name, to, _} <- record.links,
          to <- nodes(to, nil, places),
          do: {{file, :top}, to}

    read =
      for {file, tests} <- tested(closure),
          is_map_key(projects, file),
          test <- tests,
          do: {{:source, test}, {file, :top}}

    named ++ read
  end

  @doc "The project file of each app with the tests it runs."
  @spec tested(%Closure.Graph{}) :: %{Path.t() => [Path.t()]}
  def tested(%{settings: settings, tests: tests}),
    do: Enum.group_by(tests, &Settings.in_app(Settings.app_dir(settings, &1), "mix.exs"))

  @doc """
  For each `{test, cause}` of `selected`, the shortest chain of links from
  the test file, or from its helper, to a node `cause` names, a line each.
  """
  @spec chains(t(), %Closure.Graph{}, [{Path.t(), String.t()}]) :: %{Path.t() => [String.t()]}
  def chains(%__MODULE__{links: links} = graph, closure, selected) do
    reverse =
      for {from, tos} <- links,
          {to, _} <- tos,
          reduce: %{},
          do: (acc -> Map.update(acc, to, [from], &[from | &1]))

    named = links |> Map.keys() |> Enum.concat(Map.keys(reverse)) |> Enum.uniq() |> named()

    for {cause, tests} <- Enum.group_by(selected, &elem(&1, 1), &elem(&1, 0)),
        targets = Map.get(named, cause, []),
        next = walk(targets, Map.new(targets, &{&1, nil}), reverse),
        test <- tests,
        into: %{} do
      start = closure |> Closure.node_starts(test) |> Enum.find(&is_map_key(next, &1))
      {test, lines(start, next, graph)}
    end
  end

  defp named(nodes) do
    for node <- nodes,
        cause <- causes(node),
        reduce: %{},
        do: (acc -> Map.update(acc, cause, [node], &[node | &1]))
  end

  defp causes({join, path}) when join in [:source, :module], do: [path]
  defp causes({path, {:all, _module}}), do: [path]
  defp causes({path, local}), do: [path, Closure.node_cause(path, local)]

  # Breadth first from the targets: each node with the next one on the way there.
  defp walk([], next, _reverse), do: next

  defp walk(nodes, next, reverse) do
    {nodes, next} =
      for node <- nodes, from <- Map.get(reverse, node, []), reduce: {[], next} do
        {more, next} when is_map_key(next, from) -> {more, next}
        {more, next} -> {[from | more], Map.put(next, from, node)}
      end

    walk(nodes, next, reverse)
  end

  defp lines(nil, _next, _graph), do: []

  defp lines(node, next, graph) do
    case next[node] do
      nil ->
        []

      to ->
        sources = graph.links[node][to]
        reason = if :module in sources, do: " (no compiler record)", else: ""

        ["#{label(node)} -> #{label(to)}  #{Enum.join(sources, ", ")}#{reason}"] ++
          lines(to, next, graph)
    end
  end

  defp label({join, path}) when join in [:source, :module], do: path
  defp label({path, :file}), do: path
  defp label({path, {:all, module}}), do: "#{path}: #{Enum.join(module, ".")}"
  defp label({path, local}), do: Closure.node_cause(path, local)
end
