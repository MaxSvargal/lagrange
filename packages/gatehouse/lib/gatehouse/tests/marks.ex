defmodule Gatehouse.Tests.Marks do
  @moduledoc """
  Which of many starts reach each node of a graph, in one walk of it
  (`testing/FR-12279`). A mark is an integer whose bit `i` is set when the
  start at index `i` reaches the node.
  """
  @moduledoc tier: :internal

  import Bitwise

  @doc "`%{node => mark}` over the nodes that `starts`, a list of nodes for each start, reach by `edges`."
  @spec of(%{term() => [term()]}, [[term()]]) :: %{term() => pos_integer()}
  def of(edges, starts) do
    {starts, {ids, new}} = Enum.map_reduce(starts, {%{}, []}, &numbered/2)
    {ids, out} = walked(new, edges, ids, [[]])
    [order, low, part] = for _ <- 1..3, do: :atomics.new(tuple_size(out), [])

    {_next, _stack, parts} =
      starts
      |> Enum.concat()
      |> Enum.reduce({1, [], []}, &visit(&1, {out, order, low, part}, &2))

    given =
      for {ids, i} <- Enum.with_index(starts), id <- ids, reduce: %{} do
        marks -> put(marks, :atomics.get(part, id), 1 <<< i)
      end

    # A part closes after every part it reaches, so the last closed comes first.
    marks =
      Enum.reduce(parts, given, fn {id, members}, marks ->
        mark = Map.fetch!(marks, id)

        for(m <- members, to <- elem(out, m), do: :atomics.get(part, to))
        |> Enum.uniq()
        |> Enum.reduce(marks, &if(&1 == id, do: &2, else: put(&2, &1, mark)))
      end)

    for {node, id} <- ids,
        mark = marks[:atomics.get(part, id)],
        into: %{},
        do: {node, mark}
  end

  # The number of each of `nodes`; the ones not seen before go on `new`, the last first.
  defp numbered(nodes, seen) do
    Enum.map_reduce(nodes, seen, fn node, {ids, new} ->
      case ids do
        %{^node => id} ->
          {id, {ids, new}}

        _ ->
          id = map_size(ids) + 1
          {id, {Map.put(ids, node, id), [node | new]}}
      end
    end)
  end

  # The numbers of the nodes each reached node links to, by its own number.
  defp walked([], _edges, ids, out), do: {ids, out |> Enum.reverse() |> List.to_tuple()}

  defp walked(new, edges, ids, out) do
    {out, {ids, next}} =
      new
      |> Enum.reverse()
      |> Enum.reduce({out, {ids, []}}, fn node, {out, seen} ->
        {tos, seen} = edges |> Map.get(node, []) |> numbered(seen)
        {[tos | out], seen}
      end)

    walked(next, edges, ids, out)
  end

  @doc "`marks` with `mark` added to the one of `key`."
  @spec put(map(), term(), non_neg_integer()) :: map()
  def put(marks, key, mark), do: Map.update(marks, key, mark, &(&1 ||| mark))

  @doc """
  `fun.(i, items)` for each start index below `count`, in order, `items`
  those of the `{item, mark}` in `marked` that the start reaches, in the order given.
  """
  @spec each([{term(), non_neg_integer()}], non_neg_integer(), (non_neg_integer(), [term()] ->
                                                                  term())) ::
          [term()]
  def each(marked, count, fun) do
    sets = marked |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.with_index()
    index = Map.new(sets)
    items = for {item, mark} <- marked, do: {Map.fetch!(index, mark), item}
    bits = count + 7 &&& bnot(7)
    sets = for {mark, _index} <- sets, do: <<mark::little-size(bits)>>
    each = max(div(count, 4 * System.schedulers_online()), 1)

    0..(count - 1)//1
    |> Enum.chunk_every(each)
    |> Task.async_stream(
      fn chunk ->
        for i <- chunk do
          held = sets |> Enum.map(&bit?(&1, i)) |> List.to_tuple()
          fun.(i, for({set, item} <- items, elem(held, set), do: item))
        end
      end,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, results} -> results end)
  end

  defp bit?(set, i), do: (:binary.at(set, i >>> 3) &&& 1 <<< (i &&& 7)) != 0

  # Tarjan's walk: `parts` lists each set of nodes that reach one another.
  defp visit(v, {out, order, low, part} = graph, {next, stack, parts} = seen) do
    if :atomics.get(order, v) == 0 do
      :atomics.put(order, v, next)
      :atomics.put(low, v, next)

      {next_after, stack, parts} =
        Enum.reduce(elem(out, v), {next + 1, [v | stack], parts}, fn w, seen ->
          new? = :atomics.get(order, w) == 0
          seen = visit(w, graph, seen)

          cond do
            new? -> lower(low, v, :atomics.get(low, w))
            :atomics.get(part, w) == 0 -> lower(low, v, :atomics.get(order, w))
            true -> :ok
          end

          seen
        end)

      if :atomics.get(low, v) == next do
        {members, [^v | stack]} = Enum.split_while(stack, &(&1 != v))
        members = [v | members]
        Enum.each(members, &:atomics.put(part, &1, next))
        {next_after, stack, [{next, members} | parts]}
      else
        {next_after, stack, parts}
      end
    else
      seen
    end
  end

  defp lower(low, v, value),
    do: if(value < :atomics.get(low, v), do: :atomics.put(low, v, value))
end
