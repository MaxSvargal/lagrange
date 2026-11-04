defmodule Gatehouse.Graph do
  @moduledoc """
  The layer and context-graph engine (`verification/FR-067`): edges measured
  off the AST or given by `Gatehouse.Graph.Source` modules, checked against
  a layer map, a context declaration and a row-keyed baseline by the pure
  `violations/2`.

  `graph:` in `.gatehouse.exs` names the files: `layers:` (a file returning
  the layer map, or a map or keyword list holding it under `:layers`),
  `contexts:` (such a file, or the declaration itself), `baseline:`,
  `ceilings:`, `namespace:` and `sources:`.
  `root:` adds `Gatehouse.Graph.Tree` to the sources and checks the
  product against `Gatehouse.Graph.Surface`.
  """
  @moduledoc tier: :public

  alias Gatehouse.Graph.{Baseline, Contexts, References, Surface}

  @type edge :: {term(), term(), pos_integer()}

  @doc """
  `%{{from, to} => count}` over `owned`, `{path, from}` pairs: each module
  reference under `opts[:namespace]` whose segment `opts[:nodes]` maps to a
  node other than `from`. Zero counts are absent.
  """
  def measure(owned, opts) do
    namespace = Keyword.fetch!(opts, :namespace)
    nodes = Keyword.fetch!(opts, :nodes)

    owned
    |> Task.async_stream(
      fn {path, from} ->
        {from, path |> References.walk(namespace) |> References.segments(namespace)}
      end,
      timeout: :infinity
    )
    |> Enum.reduce(%{}, fn {:ok, {from, segments}}, acc ->
      Enum.reduce(segments, acc, fn segment, acc ->
        case Map.get(nodes, segment) do
          nil -> acc
          ^from -> acc
          to -> Map.update(acc, {from, to}, 1, &(&1 + 1))
        end
      end)
    end)
    |> tap(fn _ -> Gatehouse.SourceCache.save() end)
  end

  @doc "The references whose destination ranks above their source by `rank_of`."
  def reverse(references, rank_of) do
    Enum.filter(references, fn {source, _name, destination} ->
      rank_of.(source) < rank_of.(destination)
    end)
  end

  @doc """
  `references` without the `ported` ones: a reference by its edge, or by its
  source and destination under `key`.
  """
  def without_ported(references, ported, key) do
    keys =
      MapSet.new(ported, fn {source, _name, destination} -> {key.(source), key.(destination)} end)

    Enum.reject(references, fn {source, _name, destination} = reference ->
      reference in ported or {source, destination} in keys
    end)
  end

  @doc """
  The findings of `edges` against `config` (`layers:`, `contexts:`,
  `baseline:`, `ceilings:`, `surface:`, `namespace:`, `public:`), reading
  no file:

    * `rank` -- a context names one of its layer of equal or higher rank;
    * `layer` -- a context names one of a later layer in `layers:`;
    * `export` -- a context names another's module it does not export;
    * `unused export` -- an export no other context names;
    * `listed export` -- an export listed though a source exports it already;
    * `baseline` -- a context edge over its baseline row or missing from it;
    * `ceiling` -- a context listing more or fewer exports than its ceiling;
    * `stale` -- a baseline edge that carries nothing, or a ceiling row for
      no context (`testing/FR-303`);
    * `surface` -- a module of a `surface:` namespace that `surface:` lacks.

  The baseline, ceilings and surface are skipped when `nil`.
  """
  def violations(edges, config) do
    namespace = config[:namespace]
    contexts = Contexts.normalize(config[:contexts] || [])
    order = config |> Keyword.get(:layers, []) |> Enum.map(&elem(&1, 0))
    exports = Contexts.exports(contexts, config[:exports] || %{})
    public = MapSet.new(config[:public] || [])

    counts =
      Enum.reduce(edges, %{}, fn {from, to, n}, acc ->
        Map.update(acc, {from, to}, n, &(&1 + n))
      end)

    {between, into} = Enum.split_with(counts, fn {{_from, to}, _} -> is_map_key(contexts, to) end)
    between = Map.new(between)

    owned =
      for {{from, module}, n} <- into,
          module?(module),
          owner = Contexts.owner(module, contexts, namespace),
          owner != nil and owner != from,
          do: {from, module, owner, n}

    rank(between, contexts) ++
      layer(between, contexts, order) ++
      export(owned, exports, public) ++
      unused(contexts, between, owned, namespace) ++
      listed(contexts, config[:exports] || %{}) ++
      baseline(between, config[:baseline]) ++
      ceiling(contexts, config[:ceilings]) ++
      surface(into, config[:surface])
  end

  defp rank(between, contexts) do
    ranks =
      for {name, entry} <- contexts, entry[:rank] != nil, into: %{}, do: {name, entry[:rank]}

    for {from, to, n} <- Contexts.upward(between, ranks),
        contexts[from][:layer] == contexts[to][:layer],
        do:
          finding(
            "rank",
            "#{label(from)} -> #{label(to)} (#{n}): names a context of equal or higher rank"
          )
  end

  defp layer(between, contexts, order) do
    index = order |> Enum.with_index() |> Map.new()

    for {{from, to}, n} <- Enum.sort(between),
        a = index[contexts[from][:layer]],
        b = index[contexts[to][:layer]],
        a != nil and b != nil and a < b,
        do:
          finding(
            "layer",
            "#{label(from)} -> #{label(to)} (#{n}): a #{contexts[from][:layer]} context names a #{contexts[to][:layer]} context"
          )
  end

  defp export(owned, exports, public) do
    for {from, module, owner, n} <- Enum.sort(owned),
        module not in Map.get(exports, owner, []),
        not MapSet.member?(public, module),
        do:
          finding(
            "export",
            "#{label(from)} -> #{label(module)} (#{n}): not an export of #{label(owner)}"
          )
  end

  defp unused(contexts, between, owned, namespace) do
    named =
      MapSet.new(
        Enum.map(owned, &elem(&1, 1)) ++
          for(
            {{_from, to}, _} <- between,
            ns <- List.wrap(namespace || [nil]),
            do: Contexts.module(to, ns)
          )
      )

    for module <- Contexts.unused(contexts, named),
        do: finding("unused export", "#{label(module)}: an export no other context names")
  end

  defp listed(contexts, extra) do
    for {name, entry} <- Enum.sort(contexts),
        module <- entry[:exports] || [],
        module in Map.get(extra, name, []),
        do:
          finding(
            "listed export",
            "#{label(module)}: listed, though #{label(name)} exports it already"
          )
  end

  defp baseline(_between, nil), do: []

  defp baseline(between, rows) do
    rows = Map.new(rows, fn {from, to, count} -> {{from, to}, count} end)
    {over, under} = Baseline.compare(rows, between)

    for(
      {from, to, was, now} <- over,
      do:
        finding(
          "baseline",
          "#{label(from)} to #{label(to)} carries #{now}, the baseline #{was || 0}"
        )
    ) ++
      for {from, to, _was, 0} <- under,
          do:
            finding(
              "stale",
              "#{label(from)} to #{label(to)} carries none; `--write-baseline` drops the row"
            )
  end

  defp ceiling(_contexts, nil), do: []

  defp ceiling(contexts, ceilings) do
    named = MapSet.new(contexts, fn {name, _entry} -> label(name) end)

    for(
      {name, entry} <- Enum.sort(contexts),
      count = length(entry[:exports] || []),
      count != ceilings[label(name)],
      do:
        finding(
          "ceiling",
          "#{label(name)}: #{count} exports, the ceiling #{ceilings[label(name)] || "none"}"
        )
    ) ++
      for {name, _count} <- Enum.sort(ceilings),
          not MapSet.member?(named, name),
          do: finding("stale", "#{name}: a ceiling row for no context")
  end

  defp surface(_into, nil), do: []

  defp surface(into, surface) do
    namespaces = Surface.namespaces(surface)

    for {{from, module}, n} <- Enum.sort(into),
        module?(module),
        Module.concat([hd(Module.split(module))]) in namespaces,
        not MapSet.member?(surface, module),
        do:
          finding(
            "surface",
            "#{label(from)} -> #{label(module)} (#{n}): in no package's api.snapshot"
          )
  end

  defp module?(term), do: is_atom(term) and String.starts_with?(Atom.to_string(term), "Elixir.")

  defp finding(rule, message), do: %Gatehouse.Finding{rule: rule, message: message}

  defp label(term) when is_binary(term), do: term
  defp label(term), do: inspect(term)

  @doc """
  `graph:` of `root`'s `.gatehouse.exs` with its files read: `layers:` from
  the layer file, `contexts:`, `baseline:` and `ceilings:` rows, each
  source's `exported/2` merged under `exports:`, and with `root:` the
  `surface:` of the resolved dependencies.
  """
  def config(root \\ Gatehouse.Config.root()) do
    graph = Gatehouse.Config.section(:graph, root)
    declared = eval(root, graph[:layers]) || []
    layers = declared[:layers] || declared
    tree = if graph[:root], do: [Gatehouse.Graph.Tree], else: []

    [
      namespace: graph[:namespace],
      layers: layers,
      contexts: Contexts.load(root, graph[:contexts]),
      baseline: rows(root, graph[:baseline]),
      ceilings: ceilings(root, graph[:ceilings]),
      surface: graph[:root] && Surface.modules(Surface.packages()),
      exports: exports(root, graph),
      sources: tree ++ (graph[:sources] || [])
    ]
  end

  defp ceilings(_root, nil), do: nil

  defp ceilings(root, path) do
    for line <- root |> Path.join(path) |> File.read!() |> String.split("\n", trim: true),
        not String.starts_with?(line, "#"),
        [name, count | _] = String.split(line, "\t"),
        into: %{},
        do: {name, String.to_integer(String.trim(count))}
  end

  defp eval(_root, nil), do: nil
  defp eval(root, path), do: root |> Path.join(path) |> Code.eval_file() |> elem(0)

  defp rows(_root, nil), do: nil

  defp rows(root, path) do
    case File.read(Path.join(root, path)) do
      {:ok, text} -> for {{from, to}, count} <- Baseline.read(text), do: {from, to, count}
      {:error, _} -> []
    end
  end

  defp exports(root, graph) do
    for source <- graph[:sources] || [],
        Code.ensure_loaded?(source),
        function_exported?(source, :exported, 2),
        {name, modules} <- source.exported(root, graph),
        reduce: %{} do
      acc -> Map.update(acc, name, modules, &(&1 ++ modules))
    end
  end

  @doc "Every source's edges under `root`."
  def edges(root, config) do
    graph = Gatehouse.Config.section(:graph, root)
    Enum.flat_map(config[:sources], & &1.edges(root, graph))
  end
end
