defmodule Gatehouse.CodeLinks.Graph do
  @moduledoc """
  The links between the nodes of `testing/FR-1296`, each with its sources
  (`testing/FR-12203`): those between code from the compiler's records, those
  to attributes, docs and files from the text, and those only a declaration or a
  string gives from `Gatehouse.CodeLinks.Declared`. A file with no record takes
  the module links of `testing/FR-001`, and a place no link can follow is
  listed (`testing/FR-12205`). All of a module is `{path, {:all, module}}`,
  one node for each file that defines it.
  """

  alias Gatehouse.CodeLinks.Declared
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
  The graph over the scans of the node closure `closure` and the `records`
  of its files and projects, by path. `given` are links from elsewhere,
  `{from, to, source}` in the terms of a record.
  """
  @spec build(%Closure.Graph{}, map(), [tuple()]) :: t()
  def build(%{reach: reach} = closure, records, given) do
    {code, projects} = Map.split(records, Map.keys(reach.scans))
    bare = Map.drop(reach.scans, Map.keys(code))
    places = places(reach, code, bare)
    finders = Declared.finders(code)

    links =
      Enum.concat([
        Enum.flat_map(code, &recorded(&1, places, closure.settings.inert_uses)),
        Enum.flat_map(bare, &unrecorded(&1, places)),
        text(reach),
        configured(closure, projects, places),
        for(
          {from, path, module} <- Declared.found(code, finders),
          node <- code_node(from, path),
          to <- nodes({module, :all}, nil, places),
          do: {node, to, :declared}
        ),
        for(
          {node, to} <- Declared.strings(closure),
          to <- if(is_list(elem(to, 0)), do: named(to, places), else: [to]),
          do: {node, to, :source}
        ),
        for(
          {from, to, source} <- given,
          node <- nodes(from, nil, places),
          to <- nodes(to, elem(node, 0), places),
          do: {node, to, source}
        )
      ])

    %__MODULE__{
      links: Enum.reduce(links, %{}, &add/2),
      unrecorded: bare |> Map.keys() |> MapSet.new(),
      unresolved:
        for(
          {path, line, what} <-
            code |> Enum.flat_map(&Unresolved.places(&1, finders, closure.root)) |> Enum.sort(),
          do: "#{path}:#{line}: #{what}"
        )
    }
  end

  defp add({same, same, _source}, links), do: links

  defp add({from, to, source}, links) do
    Map.update(links, from, %{to => [source]}, fn tos ->
      Map.update(tos, to, [source], &Enum.sort(Enum.uniq([source | &1])))
    end)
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
  defp nodes({module, what}, here, places), do: located(parts(module), what, here, places)

  defp located(parts, what, here, places) do
    defining = Map.get(places, parts, %{})
    paths = if is_map_key(defining, here), do: [here], else: Map.keys(defining)
    for path <- paths, do: {path, local(what, parts, defining[path].names)}
  end

  defp named({parts, what}, places), do: located(parts, what, nil, places)

  defp local(what, parts, _names) when what in [:all, :body], do: {what, parts}

  defp local({name, _arity}, parts, names) do
    cond do
      name in names -> {:fun, parts, name}
      name in [:__info__, :__struct__, :behaviour_info, :module_info] -> {:body, parts}
      true -> {:all, parts}
    end
  end

  defp recorded({path, record}, places, inert_uses) do
    driven =
      for {{module, :body}, kind, {to, _}, _} <- record.links,
          kind in [:call, :macro],
          to not in @inert and inspect(to) not in inert_uses,
          into: MapSet.new(),
          do: module

    links =
      for {from, kind, to, _line} <- record.links,
          kind != :find,
          from <- from(from, kind, driven),
          node <- code_node(from, path),
          to <- nodes(to, path, places),
          do: {node, to, :compiler}

    links ++
      Enum.flat_map(record.modules, &inside(&1, path, places)) ++
      [{{:source, path}, {path, :top}, :compiler}]
  end

  # `__impl__/1` names the protocol and the type and runs neither.
  defp from({_module, {:__impl__, 1}}, _kind, _driven), do: []
  defp from({:application, _app}, _kind, _driven), do: []

  # D3: a module a body names is linked when the body can use it, or with all of the module.
  defp from({module, :body}, :name, driven) when module != nil do
    if module in driven, do: [{module, :body}, {module, :all}], else: [{module, :all}]
  end

  defp from(from, _kind, _driven), do: [from]

  defp code_node({nil, :body}, path), do: [{path, :top}]
  defp code_node({module, what}, path) when is_atom(what), do: [{path, {what, parts(module)}}]
  defp code_node({module, {name, _}}, path), do: [{path, {:fun, parts(module), name}}]

  defp inside(%{name: name} = module, path, places) do
    parts = parts(name)
    %{names: names, public: public} = places[parts][path]
    [body, all] = [{path, {:body, parts}}, {path, {:all, parts}}]

    links =
      for(name <- names, do: {{path, {:fun, parts, name}}, body}) ++
        for(name <- names, do: {{:source, path}, {path, {:fun, parts, name}}}) ++
        for(name <- public, do: {all, {path, {:fun, parts, name}}}) ++
        for(from <- implemented(module, names, places), do: {from, all}) ++
        [{all, body}, {{:source, path}, all}]

    for {from, to} <- links, do: {from, to, :compiler}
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
      for {target, impl} <- scan.impls,
          from <- located(target, :body, path, places),
          do: {from, {path, {:all, impl}}}

    links =
      Enum.flat_map(own, &[{&1, {:source, path}}, {{:source, path}, &1}]) ++
        Enum.concat(named) ++ implemented

    for {from, to} <- links, do: {from, to, :module}
  end

  # The module `parts` names, or the longest prefix the repository defines.
  defp known(parts, places) do
    shorter = for length <- (length(parts) - 1)..2//-1, do: Enum.take(parts, length)
    Enum.find([parts | shorter], &is_map_key(places, &1))
  end

  defp text(reach) do
    for {from, tos} <- reach.edges,
        to <- tos,
        text?(to),
        do: {if(match?({:all, _}, from), do: {elem(to, 0), from}, else: from), to, :source}
  end

  defp text?({:source, _path}), do: true
  defp text?({_path, :file}), do: true
  defp text?({_path, {kind, _module, _name}}), do: kind == :attr
  defp text?({_path, {kind, _module}}), do: kind == :docs
  defp text?(_code), do: false

  # The modules a configuration names, for each test of its project, and the ports.
  defp configured(closure, projects, places) do
    ports =
      for {port, targets} <- closure.reach.wiring,
          from <- located(port, :body, nil, places),
          target <- targets,
          known = known(target, places),
          to <- located(known, :all, nil, places),
          do: {from, to, :config}

    named =
      for {file, record} <- projects,
          {{:application, _}, :name, to, _} <- record.links,
          to <- nodes(to, nil, places),
          do: {{file, :top}, to, :config}

    read =
      for test <- closure.tests,
          file = project(closure, test),
          is_map_key(projects, file),
          do: {{:source, test}, {file, :top}, :config}

    ports ++ named ++ read
  end

  @doc "The project file of the app that runs `test`."
  @spec project(%Closure.Graph{}, Path.t()) :: Path.t()
  def project(%{settings: settings}, test),
    do: Settings.in_app(Settings.app_dir(settings, test), "mix.exs")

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

  defp causes({:source, path}), do: [path]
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

  defp label({:source, path}), do: path
  defp label({path, :file}), do: path
  defp label({path, {:all, module}}), do: "#{path}: #{Enum.join(module, ".")}"
  defp label({path, local}), do: Closure.node_cause(path, local)
end
