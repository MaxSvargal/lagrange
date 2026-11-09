defmodule Gatehouse.Graph.Ranks do
  @moduledoc """
  Ranks proposed from today's context edges (`verification/FR-997`): within
  each layer, the missing layer included, the unranked contexts on a cycle
  share one rank, and each ranks one above the highest rank it names. A
  hand rank is kept and counts as the rank of what names it.
  """

  alias Gatehouse.Graph.Contexts

  @type name :: term()

  # The proposed rank of each context of `contexts` that has none, and the
  # edges of `counts` (`%{{from, to} => n}`) that still name a context of the
  # same layer and equal or higher rank, as `[{from, to, n}]`.
  @doc false
  @spec seed(Enumerable.t(), %{{name(), name()} => pos_integer()}) ::
          {%{name() => pos_integer()}, [{name(), name(), pos_integer()}]}
  def seed(contexts, counts) do
    contexts = Contexts.normalize(contexts)
    hand = for {name, entry} <- contexts, entry[:rank] != nil, into: %{}, do: {name, entry[:rank]}

    proposed =
      contexts
      |> Enum.group_by(fn {_name, entry} -> entry[:layer] end, &elem(&1, 0))
      |> Enum.reduce(%{}, fn {_layer, names}, acc ->
        Map.merge(acc, layer(names, counts, hand))
      end)

    breaking =
      for {from, to, n} <- Contexts.upward(counts, Map.merge(proposed, hand)),
          contexts[from][:layer] == contexts[to][:layer],
          do: {from, to, n}

    {proposed, breaking}
  end

  # What `mix gatehouse.graph --seed-ranks` prints for `edges` under the
  # graph `config`: a `rank:` line per proposed rank, lowest first, then each
  # edge that breaks the order.
  @doc false
  @spec report([{name(), term(), pos_integer()}], keyword()) :: [String.t()]
  def report(edges, config) do
    contexts = config[:contexts] || []
    names = Contexts.normalize(contexts)

    counts =
      for {from, to, n} <- edges,
          is_map_key(names, from) and is_map_key(names, to),
          reduce: %{} do
        acc -> Map.update(acc, {from, to}, n, &(&1 + n))
      end

    {proposed, breaking} = seed(contexts, counts)

    ranks =
      for {name, rank} <- Enum.sort_by(proposed, fn {name, rank} -> {rank, inspect(name)} end),
          do: "#{inspect(name)}: rank: #{rank}"

    edges =
      for {from, to, n} <- breaking,
          do: "breaking: #{inspect(from)} -> #{inspect(to)} (#{n})"

    ["Proposed ranks: add each `rank:` to its context's entry" | ranks] ++ edges
  end

  defp layer(names, counts, hand) do
    members = MapSet.new(names)
    open = Enum.reject(names, &is_map_key(hand, &1))

    names_of = fn name ->
      for {{^name, to}, _n} <- counts, to != name, MapSet.member?(members, to), do: to
    end

    graph = :digraph.new()

    try do
      Enum.each(open, &:digraph.add_vertex(graph, &1))

      for from <- open,
          to <- names_of.(from),
          not is_map_key(hand, to),
          do: :digraph.add_edge(graph, from, to)

      condensed = :digraph_utils.condensation(graph)

      try do
        condensed |> :digraph_utils.topsort() |> Enum.reverse() |> rank_components(names_of, hand)
      after
        :digraph.delete(condensed)
      end
    after
      :digraph.delete(graph)
    end
  end

  # Each component one above the highest rank among the contexts it names
  # outside itself, a hand-ranked context counting at its own rank.
  defp rank_components(components, names_of, hand) do
    Enum.reduce(components, %{}, fn component, ranks ->
      named =
        for name <- component,
            to <- names_of.(name),
            to not in component,
            do: Map.get(hand, to) || Map.fetch!(ranks, to)

      rank = Enum.max(named, fn -> 0 end) + 1
      Enum.reduce(component, ranks, &Map.put(&2, &1, rank))
    end)
  end
end
