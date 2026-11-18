defmodule Gatehouse.OpenSpec.InferredDependencies do
  @moduledoc """
  A module an open change uses and another open change's contract adds is
  a dependency (`verification/FR-1022`). A use is a backticked module in the
  change's proposal, design, tasks or delta specs outside fenced code
  (`SpecRefs.modules/1`), or a relationship `destination:` in its contract;
  an adder lists the module under `resources:` with `operation: added`. A
  use the tree defines by that exact name needs nothing, and an adder
  reachable through `depends_on` is enough. Two adders of one module are a
  finding of their own. Findings block under `GATEHOUSE_ACTOR=agent` and
  warn otherwise; `fix/3` adds each missing adder unless it closes a cycle.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{ArchiveIndex, DependencyMet, Metadata, Roadmap, SpecRefs, Tree}

  @type missing :: %{
          change: String.t(),
          adder: String.t(),
          module: String.t(),
          cycle: [String.t()] | nil
        }
  @type report :: %{missing: [missing()], twice: [%{module: String.t(), changes: [String.t()]}]}

  @impl true
  def findings(root) do
    settings = Gatehouse.OpenSpec.settings(root)
    findings(Tree.load(root, settings), settings, Gatehouse.Actor.current())
  end

  @doc "The findings of `tree`'s `report/2`: blocking for an `:agent`, advisory for anyone else."
  @spec findings(Tree.t(), keyword(), Gatehouse.Actor.t()) :: [Finding.t()]
  def findings(%Tree{} = tree, settings, actor) do
    yaml = Map.new(tree.changes, &{&1.id, &1.yaml_path})
    report = report(tree, settings)

    rows =
      for(row <- report.missing, do: {yaml[row.change], missing_message(row)}) ++
        for row <- report.twice, do: {yaml[hd(row.changes)], twice_message(row)}

    for {file, message} <- rows do
      %Finding{
        rule: "inferred dependency",
        file: file,
        advisory: actor != :agent,
        message: message
      }
    end
  end

  @doc """
  Each use of `tree` whose single adder the change does not reach, with the
  path from the adder back to the change when adding it would close a
  cycle, and each module two or more open contracts add.
  """
  @spec report(Tree.t(), keyword()) :: report()
  def report(%Tree{} = tree, settings) do
    contracts = Map.new(tree.changes, &{&1.id, contract(tree, &1, settings)})
    adders = adders(tree.changes, contracts)
    single = for {module, [id]} <- adders, into: %{}, do: {module, id}
    graph = graph(tree)

    candidates =
      for change <- tree.changes,
          reached = Roadmap.reachable(graph, change.id),
          module <- uses(tree, change, contracts[change.id]),
          adder = single[module],
          adder not in [nil, change.id],
          not MapSet.member?(reached, adder),
          do: {change.id, adder, module}

    defined =
      if candidates == [], do: MapSet.new(), else: DependencyMet.defined(tree.root, settings)

    missing =
      for {id, adder, module} <- candidates,
          not MapSet.member?(defined, module),
          do: %{change: id, adder: adder, module: module, cycle: path(graph, adder, id)}

    twice = for {module, [_, _ | _] = ids} <- adders, do: %{module: module, changes: ids}

    %{missing: missing, twice: Enum.sort(twice)}
  end

  @doc """
  Adds each missing adder of `report/2` to its change's `depends_on` with
  `Metadata.put!/3`, one change at a time, refusing an edge that would
  close a cycle with the edges already in the tree or added before it.
  Returns the added `{change, adder}` edges and the refused rows.
  """
  @spec fix(Path.t(), Tree.t(), keyword()) :: %{
          added: [{String.t(), String.t()}],
          refused: [missing()]
        }
  def fix(root, %Tree{} = tree, settings) do
    rows =
      tree |> report(settings) |> Map.fetch!(:missing) |> Enum.uniq_by(&{&1.change, &1.adder})

    {_graph, added, refused} =
      Enum.reduce(rows, {graph(tree), [], []}, fn row, {graph, added, refused} ->
        case path(graph, row.adder, row.change) do
          nil ->
            graph = update_in(graph, [:open, row.change], &Enum.sort([row.adder | &1 || []]))
            {graph, added ++ [{row.change, row.adder}], refused}

          cycle ->
            {graph, added, refused ++ [%{row | cycle: cycle}]}
        end
      end)

    by_id = Map.new(tree.changes, &{&1.id, &1})

    for {id, edges} <- Enum.group_by(added, &elem(&1, 0), &elem(&1, 1)) do
      change = by_id[id]
      deps = Metadata.names(change.metadata, "depends_on") ++ edges
      Metadata.put!(Path.join(root, change.yaml_path), "depends_on", deps)
    end

    %{added: added, refused: refused}
  end

  @doc "The keys of `change`'s contract: `contract.yaml`, else the `proposed_contract:` path, else `%{}`."
  @spec contract(Tree.t(), Tree.change(), keyword()) :: map()
  def contract(%Tree{} = tree, change, settings) do
    Enum.find_value(["contract.yaml" | List.wrap(settings[:proposed_contract])], %{}, fn name ->
      with {:ok, text} <- File.read(Path.join([tree.root, change.dir, name])),
           {:ok, keys} <- Metadata.parse(text) do
        keys
      else
        _ -> nil
      end
    end)
  end

  @doc "The `resources:` entries of `contract` that name a `module:`."
  @spec resources(map()) :: [map()]
  def resources(contract) do
    for %{"module" => module} = resource <- List.wrap(contract["resources"]),
        is_binary(module),
        do: resource
  end

  defp adders(changes, contracts) do
    for change <- changes,
        %{"operation" => "added", "module" => module} <- resources(contracts[change.id]),
        reduce: %{} do
      acc -> Map.update(acc, module, [change.id], &Enum.uniq(&1 ++ [change.id]))
    end
  end

  defp uses(tree, change, contract) do
    files =
      for name <- ["proposal.md", "design.md"],
          {:ok, body} <- [File.read(Path.join([tree.root, change.dir, name]))],
          do: body

    texts = files ++ [change.tasks || ""] ++ Enum.map(change.deltas, &elem(&1, 2))

    destinations =
      for resource <- resources(contract),
          %{"destination" => destination} <- List.wrap(resource["relationships"]),
          is_binary(destination),
          do: destination

    Enum.uniq(Enum.flat_map(texts, &SpecRefs.modules/1) ++ destinations)
  end

  defp graph(tree), do: Roadmap.graph(tree, ArchiveIndex.changes(tree.root), rule: :archived)

  # The changes from `from` to `to` through open dependencies, or `nil`.
  defp path(graph, from, to), do: walk([[from]], graph, to, MapSet.new([from]))

  defp walk([], _graph, _to, _seen), do: nil
  defp walk([[to | _] = reversed | _rest], _graph, to, _seen), do: Enum.reverse(reversed)

  defp walk([[at | _] = reversed | rest], graph, to, seen) do
    next = for dep <- graph.open[at] || [], not MapSet.member?(seen, dep), do: [dep | reversed]
    walk(rest ++ next, graph, to, MapSet.union(seen, MapSet.new(next, &hd/1)))
  end

  defp missing_message(%{change: change, adder: adder, module: module} = row) do
    head =
      "#{change} uses `#{module}`, which #{adder}'s contract adds and the tree does not define, " <>
        "but #{change} does not reach #{adder} through `depends_on`"

    case row.cycle do
      nil ->
        head <> "; `mix gatehouse.openspec.status --fix` adds #{adder} to its `depends_on`"

      cycle ->
        steps = Enum.zip_with([change | cycle], cycle, &"#{&1} depends on #{&2}")

        head <>
          "; adding it would close a dependency cycle: " <>
          Enum.join(steps, ", ") <> "; a person settles the order"
    end
  end

  defp twice_message(%{module: module, changes: changes}) do
    "`#{module}` is added by the contracts of #{Enum.join(changes, " and ")}; " <>
      "a person settles which change adds it"
  end
end
